# Measuring idle CPU cost

Use this diagnostic for a quiet fortress with a fixed camera and Classic ASCII turned on. The collector stays outside the game package. The analyzer reads local data only. It does not start a game, change affinity, open a port or install a mod.

## Run the offline checks

```text
python -I -B tools/test-idle-pairs.py
python -I -B tools/idle-pairs.py blank reblank button confirm left right
```

The second command takes directories containing completed trials and prints JSON. Pass a subset to inspect an unfinished series. Missing controls produce warnings. The analyzer treats positive percentages as overhead or slowdown. A negative value can reflect differences between the simulations or the scheduler.

## Record a pair

Use only disposable, independent, unsaved test worlds cloned from the same starting point. Load DFHack with the same measurement harness on both sides. Require a paused default fortress screen, 100 simulation ticks per second and 50 graphics frames per second as caps. Keep autosave off. Close without saving. The fixture must verify its own installation and test save before invoking any code.

In the paused game, load `tests/fortress-idle-pairs.lua` as a Lua chunk with arguments `'test-copy'` and the initial role. It returns a table. A minus sign means no AW. A plus sign means AW with the button visible. Zero means AW with the button hidden via its normal site setting. Visibility tests change the temporary site's in-memory preferences. Keep the overlay enabled.

1. Verify the initial screen with `screen()` between rendered frames. For a visibility trial, call `set('0')`, let several frames render, verify the hidden screen and call `restore()`.
2. Start both worlds on the same monotonic clock. Every 16 seconds call `set(role)` for the next slot. Apply CPU placement changes during warm-up. Each process gets one of two disjoint groups. Collect no measurements for the first four seconds.
3. Record `sample(milliseconds, render_count, previous_world_tick)` at seconds 4, 10 and 16 of the slot. Track frame interval histograms over the two 6-second windows. Pass nil for the first previous tick. The helper checks camera, popup queue, idle behavior counters and actual widget visibility. Stop and retain partial logs if any check fails. A false pause flag alone is insufficient evidence of progress.
4. Pause, call `restore()` even on failure, and verify the final screen. Keep scripted input, checksums, scans and other benchmarks outside measured intervals.

## Input format

Each experiment has a `plan.json`, `metrics.csv`, and subdirectories `L` and `R` with `samples.csv` and `result.txt`. Use UTF-8, no CSV headers. Store numeric measurements and roles only.

- `case` in the plan is `blank` or `reblank` for two stock games, `button` or `confirm` for complementary visibility with both games running AW, or `left` and `right` for AW visible on only the specified side. Repeat the visibility and blank comparisons with opposite assignments. Stock means DFHack without AW.
- `start` is the common start in monotonic milliseconds. `pins` is a 16-digit binary string identifying the left processor group. `treatment` assigns the left process to the visible or placebo role on 1 and the right on 0. `sequences` contains the two 16-character role strings. Balance treatment and processor groups in each set of four slots. Use ABBA or BAAB for treatment and AABB or BBAA for placement.
- Each OS row contains clock, cumulative idle and total system time including idle, then five counters per game (left first), then the zero-based slot. The five counters are cumulative kernel time, user time, process cycles, earliest observed thread CPU time and a separate initially busy worker's CPU time. Use 100 ns units for CPU times. Select the threads once, bind measurements to the verified process lifetime and keep measuring through the final frame. Do not infer thread responsibilities from these labels.
- Each game row contains one-based slot, boundary index 0 through 2, all 13 values from the helper and a final frame histogram such as `16=1;17=352`. The histogram must account for every millisecond and frame in the window. A successful result file contains five space-separated fields, e.g. `blank L 48 25580 complete`. The fourth field is the actual final game tick.

## Interpretation

Per-tick CPU time is process CPU per second divided by simulation ticks per second. `rate_effect_pp` is the remaining percentage-point change after accounting for CPU per second. `cycles_tick` and `cycles_ms` help distinguish instruction scheduling and frequency effects. DFHack overlay counters have a different clock and scope. Do not subtract them from OS CPU time.

The all-window result keeps load spikes. Aligned windows require at most 125 ms skew and 500 ms OS sampling gaps. Quiet windows additionally require other machine load averaging at most 35% with a range of at most 15 percentage points over six one-second observations. This is machine-wide load, not load per CPU group. Quiet groups include only complete sets of four slots. `left` and `first_group` show the fixed-side and placement comparisons regardless of assigned treatment.

Bands resample complete four-slot groups 2,000 times and show the 2.5th, 95th and 97.5th percentiles. Groups within the same game are correlated. A clear warning list alone never certifies a performance budget. Check the blank noise, each mirrored run, full quiet groups, frame tails and whether the worlds diverged. Never subtract the absolute blank difference from the measured cost.
