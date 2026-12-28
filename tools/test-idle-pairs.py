"""Run with python -I -B tools/test-idle-pairs.py. No game or files created."""
import importlib.util
import json
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location('idle_pairs', Path(__file__).with_name('idle-pairs.py'))
idle = importlib.util.module_from_spec(spec)
spec.loader.exec_module(idle)


def logs():
    pins = '0011110000111100'
    flags = '1001011001101001'
    shown = ''.join('+' if x == '1' else '0' for x in flags)
    hidden = ''.join('0' if x == '1' else '+' for x in flags)
    plan = dict(case='button', start=1000, pins=pins, treatment=flags,
                sequences=[shown, hidden])
    os = []
    for t in range(0, 258000, 200):
        # The collector changes affinity after the previous interval closes.
        block = min(15, max(0, (t-1000-220)//16000))
        cpu = [t*500, t*9500, t*1000, t*4000, t*2000]
        os.append([t,t*160000,t*200000,*cpu,*cpu,block])
    result = {'metrics.csv': os}
    for side, seq in zip('LR', (shown, hidden)):
        data = []
        icon = 0
        for i,role in enumerate(seq):
            for slot in range(3):
                t = 1000+i*16000+4000+slot*6000
                icon += int(role == '+')
                row = [i+1, slot, t, t//10, t//20, t, t, t, icon, 10000,
                       351, 12, 33, 67, role, '20=300' if slot else '20=200']
                data.append(list(map(str, row)))
        result[side] = data
    return plan, result


def decode(plan, data):
    def read(path, *args, **kw):
        if path.name == 'plan.json':
            return json.dumps(plan)
        return 'button %s 48 25700 complete' % path.parent.name

    def log(path, limit):
        return data['metrics.csv' if path.name == 'metrics.csv' else path.parent.name]

    with patch.object(Path, 'read_text', read), patch.object(idle, 'rows', log):
        return idle.read(Path('fixture'))


class IdlePairs(unittest.TestCase):
    def test_valid(self):
        pairs = decode(*logs())
        stats = idle.summarize(pairs)
        self.assertEqual(32, stats['quiet_groups']['n'])
        self.assertEqual(16, stats['all']['group0'])
        self.assertEqual(20, stats['all']['control']['p99'])
        self.assertEqual(0, stats['all']['cpu_tick'])
        self.assertEqual([0,0,0], stats['bands']['cpu_tick'])
        self.assertEqual(32, stats['all']['target']['icon_ms'])
        self.assertEqual(0, stats['all']['control']['icon_ms'])

    def test_stopped_world(self):
        p,d = logs()
        d['L'][1][3] = d['L'][0][3]
        with self.assertRaisesRegex(ValueError, 'paused'):
            decode(p,d)

    def test_bad_screen_or_imbalance(self):
        p,d = logs()
        d['L'][1][-2] = '0'
        with self.assertRaisesRegex(ValueError, 'launcher'):
            decode(p,d)
        p['pins'] = '0'*16
        with self.assertRaisesRegex(ValueError, 'unbalanced'):
            decode(p,d)

    def test_wrong_frame_count(self):
        p,d = logs()
        d['L'][2][-1] = '20=299'
        with self.assertRaisesRegex(ValueError, 'histogram'):
            decode(p,d)

    def test_adjacent_os_sample_vs_active_change(self):
        p,d = logs()
        d['metrics.csv'][166][-1] = 2  # 33.2s is outside the second slot.
        pairs = decode(p,d)
        self.assertFalse(pairs[3]['aligned'])
        self.assertFalse(pairs[3]['quiet'])
        d['metrics.csv'][164][-1] = 2  # 32.8s is inside it.
        with self.assertRaisesRegex(ValueError, 'wrong CPU group'):
            decode(p,d)

    def test_denominator_effect(self):
        pairs = decode(*logs())
        for pair in pairs:
            pair[pair['target']]['ticks'] //= 2
        stats = idle.compare(pairs)
        self.assertEqual(0, stats['cpu_sec'])
        self.assertEqual(100, stats['cpu_tick'])
        self.assertEqual(50, stats['tps'])
        self.assertEqual(100, stats['rate_effect_pp'])

    def test_no_pass_from_offsetting_blank_noise(self):
        pairs = decode(*logs())
        for p in pairs:
            p[p['target']]['cpu'] *= 1.04 if p['block'] <= 8 else .96
        s = idle.summarize(pairs)
        self.assertAlmostEqual(0, s['all']['cpu_tick'])
        self.assertIn('blank: cpu_tick noise reaches budget',idle.budget_warnings({'blank':s}))

    def test_camera_mismatch(self):
        p,d = logs()
        d['R'][10][12] = '42'
        with self.assertRaisesRegex(ValueError, 'camera'):
            decode(p,d)

    def test_no_cherry_picking(self):
        pairs = decode(*logs())
        pairs[0]['quiet'] = False
        stats = idle.summarize(pairs)
        self.assertEqual(31, stats['quiet']['n'])
        self.assertEqual(24, stats['quiet_groups']['n'])
        self.assertEqual(32, stats['all']['n'])


if __name__ == '__main__':
    unittest.main()
