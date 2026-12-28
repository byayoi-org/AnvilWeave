"""Analyze paired DFHack idle traces offline. Reads only JSON and numeric logs.

Run with one or more experiment folders. A blank pair gets the same placebo
assignment as button pairs. For a mixed pair the normal AW process is always
the treatment. Positive percentages mean increased cost or lower throughput.
"""
import argparse
import bisect
import collections
import csv
import json
import math
from pathlib import Path
import random
import statistics


def require(condition, message):
    if not condition:
        raise ValueError(message)


def percentile(values, fraction):
    return sorted(values)[max(0, math.ceil(len(values) * fraction) - 1)]


def interpolate(a, b, t):
    require(a[0] <= t <= b[0] and a[0] < b[0], 'bad OS sample interval')
    f = (t - a[0]) / (b[0] - a[0])
    return [x + f * (y - x) for x, y in zip(a, b)]


def rows(path, limit):
    require(path.stat().st_size <= 2_000_000, 'oversized input')
    with path.open(encoding='utf-8-sig', newline='') as f:
        data = list(csv.reader(f))
    require(0 < len(data) <= limit, 'missing or excessive rows')
    return data


def read_plan(folder):
    plan = json.loads((folder / 'plan.json').read_text('utf-8-sig'))
    name = plan['case']
    require(name in ('blank', 'reblank', 'button', 'left', 'right', 'confirm'), 'unknown comparison')
    seq = plan['sequences']
    pins, flags = plan['pins'], plan['treatment']
    require(len(pins) == len(flags) == 16 and len(seq) == 2, 'incomplete design')
    require(all(len(s) == 16 for s in seq), 'bad sequence length')
    for begin in range(0, 16, 4):
        quad = list(zip(pins[begin:begin+4], flags[begin:begin+4]))
        require(set(quad) == {('0','0'),('0','1'),('1','0'),('1','1')}, 'unbalanced design')
        require(quad[0][1] == quad[-1][1] and quad[1][1] == quad[2][1], 'not an ABBA group')
    for i, label in enumerate(flags):
        pair = seq[0][i] + seq[1][i]
        expected = {'blank': '--', 'reblank': '--', 'left': '+-', 'right': '-+'}.get(name)
        require(pair == (expected or ('+0' if label == '1' else '0+')), 'wrong treatment')
    return plan


def histogram(s):
    hist = collections.Counter()
    for term in s.split(';'):
        duration, count = map(int, term.split('='))
        require(duration >= 0 and count > 0, 'bad histogram')
        hist[duration] += count
    return hist


def read(folder):
    plan = read_plan(folder)
    case = plan['case']
    os = [list(map(int, r)) for r in rows(folder / 'metrics.csv', 5000)]
    require(all(len(r) == 14 for r in os), 'wrong OS counters')
    clock = [r[0] for r in os]
    require(all(v < w for v, w in zip(clock, clock[1:])), 'non-monotonic OS clock')

    def at(t):
        i = bisect.bisect_left(clock, t)
        require(0 < i < len(os), 'missing boundary bracket')
        return interpolate(os[i-1], os[i], t)

    def load(t):
        a, b = at(t), at(t+1000)
        other = sum(b[j]-a[j] for j in (1, 3, 4, 8, 9))
        require(b[2] > a[2], 'system counter stopped')
        return 100 * (1 - other / (b[2]-a[2]))

    pairs = {}
    camera = None
    for side, key in enumerate(('L', 'R')):
        root = folder / key
        meta = (root/'result.txt').read_text('utf-8-sig').split()
        require(len(meta) == 5 and meta[:3] == [case, key, '48'] and meta[-1] == 'complete',
                'incomplete trial or native interruption')
        data = rows(root/'samples.csv', 48)
        require(len(data) == 48, 'incomplete samples')
        for pos, row in enumerate(data):
            require(len(row) == 16, 'wrong sample format')
            v = list(map(int, row[:-2]))
            block, slot, t, tick, frames = v[:5]
            require((block-1,slot) == divmod(pos,3), 'missing slot')
            require(row[-2] == plan['sequences'][side][block-1], 'launcher state changed')
            if camera is None:
                camera = v[11:14]
            require(v[10] > 0 and v[11:14] == camera, 'wrong camera or units')
            target = plan['start'] + (block-1)*16000 + 4000 + slot*6000
            require(0 <= t-target < 1000, 'stalled frame or missed boundary')
            if slot:
                dt, nt, nf = t-u[2], tick-u[3], frames-u[4]
                require(min(dt, nt, nf) > 0, 'paused or non-monotonic game')
                hist = histogram(row[-1])
                require(sum(hist.values()) == nf and sum(k*n for k,n in hist.items()) == dt,
                        'inconsistent frame histogram')
                lo, hi = bisect.bisect_left(clock, u[2]), bisect.bisect_right(clock, t)
                require(lo > 0 and hi < len(clock) and hi-lo >= 8, 'missing OS observations')
                # Outside interpolation brackets can cross a placement change
                # under contention. Preserve the raw result but exclude that
                # pair from the aligned and quiet samples. A change *inside*
                # the measured interval invalidates the run.
                require(all(r[-1] == block-1 for r in os[lo:hi]), 'wrong CPU group')
                bracket_ok = os[lo-1][-1] == os[hi][-1] == block-1
                gaps = max(clock[j]-clock[j-1] for j in range(lo, hi+1))
                a, b = at(u[2]), at(t)
                start = 3 + 5*side
                k, usr, cycles, first, worker = [b[j]-a[j] for j in range(start, start+5)]
                require(min(k,usr,first,worker) >= 0 and cycles > 0, 'OS counter reset')
                require(all(v[j] >= u[j] for j in (5,6,7,8)), 'DFHack counter reset')
                p = pairs.setdefault((block,slot), dict(case=case, block=block, slot=slot))
                p[key] = dict(role=row[-2], group=int(plan['pins'][block-1]) ^ side,
                    start=u[2], end=t, ms=dt, ticks=nt, frames=nf, game_tick=tick,
                    active=v[10], lag=t-target, os_gap=gaps, bracket_ok=bracket_ok, cycles=cycles,
                    cpu=(k+usr)/10000, kernel=k/10000, first=first/10000, worker=worker/10000,
                    update=v[5]-u[5], lua=v[6]-u[6], overlay=v[7]-u[7], icon=v[8]-u[8],
                    heap_kib=v[9], histogram=hist)
                if row[-2] == '-':
                    require(v[8] == 0, 'launcher in blank game')
            u = v
        require(int(meta[3]) == tick, 'incomplete last row')
    for p in pairs.values():
        i, j = p['block']-1, p['slot']-1
        a,b = p['L'],p['R']
        start = plan['start'] + i*16000 + 4000 + j*6000
        bg = [load(start+dt) for dt in range(0,6000,1000)]
        p['target'] = {'left':'L', 'right':'R'}.get(case, 'L' if plan['treatment'][i]=='1' else 'R')
        p['skew'] = max(abs(a[k]-b[k]) for k in ('start','end'))
        p['other_load'] = statistics.mean(bg)
        p['spread'] = max(bg)-min(bg)
        p['aligned'] = (a['bracket_ok'] and b['bracket_ok'] and p['skew'] <= 125
                        and max(a['os_gap'],b['os_gap']) <= 500)
        p['quiet'] = p['aligned'] and p['other_load'] <= 35 and p['spread'] <= 15
        p['active_gap'] = abs(a['active']-b['active'])
        p['tick_gap'] = abs(a['game_tick']-b['game_tick'])
    return list(pairs.values())


def side(p, assignment):
    if assignment == 'left':
        return 'L'
    if assignment == 'first_group':
        return 'L' if p['L']['group'] == 0 else 'R'
    return p['target']


def split(pairs, assignment='target'):
    target, reference = [], []
    for p in pairs:
        k = side(p, assignment)
        target.append(p[k])
        reference.append(p['R' if k=='L' else 'L'])
    return target, reference


def total(group):
    def s(k):
        return sum(w[k] for w in group)
    ticks, ms, frames = s('ticks'),s('ms'),s('frames')
    hist = collections.Counter()
    for w in group:
        hist.update(w['histogram'])

    def frame_ms(q):
        left = math.ceil(frames*q)
        for t, n in sorted(hist.items()):
            left -= n
            if left <= 0:
                return t

    result = dict(ms=ms, ticks=ticks, frames=frames, tps=ticks*1000/ms, fps=frames*1000/ms,
        cpu_sec=s('cpu')*1000/ms, cpu_tick=s('cpu')/ticks, cycles_tick=s('cycles')/ticks,
        cycles_ms=s('cycles')/s('cpu'), p95=frame_ms(.95), p99=frame_ms(.99),
        long_frames=sum(n for t,n in hist.items() if t>=64), icon_ms=s('icon'),
        icon_us_frame=1000*s('icon')/frames, heap_peak=max(w['heap_kib'] for w in group))
    for field in ('kernel','first','worker','overlay','lua','update'):
        result[field+'_tick'] = s(field)/ticks
    return result


def compare(pairs, assignment='target'):
    if not pairs:
        return dict(n=0)
    a,b = split(pairs, assignment)
    y,x = total(a),total(b)
    out = dict(n=len(pairs), target=y, control=x,
        background=statistics.mean(p['other_load'] for p in pairs),
        skew=max(p['skew'] for p in pairs), tick_gap=max(p['tick_gap'] for p in pairs),
        active_gap=max(p['active_gap'] for p in pairs), group0=sum(w['group']==0 for w in a))
    for k in ('cpu_tick','cpu_sec','cycles_tick','cycles_ms','fps','tps'):
        out[k] = (y[k]/x[k]-1)*(-100 if k in ('fps','tps') else 100)
    # Exact decomposition, defined by changing the numerator first. The
    # second term includes the interaction, so the two terms add to cpu_tick.
    out['rate_effect_pp'] = out['cpu_tick'] - out['cpu_sec']
    for k in ('first_tick','worker_tick','kernel_tick','overlay_tick','lua_tick','cpu_tick'):
        out[k+'_delta_us'] = (y[k]-x[k])*1000
    out['other_threads_delta_us'] = out['cpu_tick_delta_us'] - out['first_tick_delta_us'] - out['worker_tick_delta_us']
    return out


def summarize(pairs):
    groups = collections.defaultdict(list)
    for p in pairs:
        groups[p['case'], (p['block']-1)//4].append(p)
    require(all(len(group)==8 for group in groups.values()), 'incomplete group')
    blocks = [compare(g) for g in groups.values()]
    balanced = [p for g in groups.values() if all(w['quiet'] for w in g) for p in g]
    out = dict(all=compare(pairs), quiet=compare([p for p in pairs if p['quiet']]),
        aligned_only=compare([p for p in pairs if p['aligned']]),
        quiet_groups=compare(balanced), left=compare(pairs,'left'), first_group=compare(pairs,'first_group'),
        groups=blocks, aligned=sum(p['aligned'] for p in pairs))
    # Resample four-slot blocks. Repeated windows within a world are correlated;
    # these percentiles describe variability, not independent launch-level CIs.
    rng=random.Random(2525)
    bands={k:[] for k in ('cpu_tick','fps','tps')}
    for _ in range(2000):
        subset=rng.choices(blocks,k=len(blocks))
        def rate(col,measure):
            raw={'tps':'ticks','fps':'frames','cpu_tick':'cpu_tick'}[measure]
            if raw=='cpu_tick':
                return sum(q[col][raw]*q[col]['ticks'] for q in subset)/sum(q[col]['ticks'] for q in subset)
            return sum(q[col][raw] for q in subset)/sum(q[col]['ms'] for q in subset)
        for k,values in bands.items():
            values.append((rate('target',k)/rate('control',k)-1)*(100 if k=='cpu_tick' else -100))
    out['bands']={k:[percentile(v,q) for q in (.025,.95,.975)] for k,v in bands.items()}
    out['group_abs_p95'] = {
        k:percentile([abs(g[k]) for g in blocks],.95) for k in bands}
    return out


def budget_warnings(summary, percent=1.0):
    """Reasons to withhold a stability claim. No automatic pass from pooled means."""
    reasons = []
    for name in ('blank', 'reblank', 'visibility', 'standalone'):
        if name not in summary:
            reasons.append(name + ': missing comparison')
            continue
        run = summary[name]
        if run['aligned'] != run['all']['n']:
            reasons.append(name + ': poorly aligned windows')
        if not run['quiet_groups']['n']:
            reasons.append(name + ': no complete low-load group')
        for metric in ('tps','fps','cpu_tick'):
            if name in ('blank','reblank') and run['group_abs_p95'][metric] >= percent:
                reasons.append(name + ': ' + metric + ' noise reaches budget')
            if name not in ('blank','reblank') and run['bands'][metric][1] >= percent:
                reasons.append(name + ': ' + metric + ' upper percentile reaches budget')
    for name in ('left','right','button','confirm'):
        if name in summary and any(summary[name]['all'][k] >= percent for k in ('cpu_tick','tps','fps')):
            reasons.append(name + ': single run reaches budget')
    return reasons


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folders',type=Path,nargs='+')
    args = parser.parse_args()
    raw = [p for folder in args.folders for p in read(folder)]
    require(len(set(p['case'] for p in raw))*32==len(raw), 'duplicate experiment')
    summary = {case:summarize([p for p in raw if p['case']==case]) for case in sorted(set(p['case'] for p in raw))}
    for key, cases in [('standalone',('left','right')),('visibility',('button','confirm')),
                       ('placebo',('blank','reblank'))]:
        if all(case in summary for case in cases):
            summary[key] = summarize([p for p in raw if p['case'] in cases])
    print(json.dumps(dict(summary=summary, windows=raw, warnings=budget_warnings(summary)),allow_nan=False))


if __name__=='__main__':
    main()
