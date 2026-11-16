# Phase 1 demo checklist (firmware task 24)

Run from the repo root, racket plugged in over USB, a Terminal with Bluetooth permission. Tick each line on the bench;
the demo passes when every line is ticked and `make ci` is green.

## 0. Gates
- [ ] `make ci` exits 0 (host tests, golden replay, firmware build).
- [ ] `uv run --group bench python tools/check_task_doc.py --port /dev/cu.usbmodem*` prints `task stacks ok`
      (the port number changes between USB sockets: `ls /dev/cu.usbmodem*`)
      (or use `~/.local/share/uv/tools/platformio/bin/python`, which has pyserial).

## 1. Hits live
- [ ] `uv run --group bench python firmware/bench/cli.py --seconds 60`
- [ ] First lines: `firmware 2.0.0, protocol 2.0 ... imu ok True, mic ok True`.
- [ ] Swing into your palm 5 times: five `HIT` lines, each with a wall-clock time, a peak in g that matches how hard
      you hit, and the racket's analysis (stroke, spin, swing km/h, ball ~km/h marked est.) or
      `analysis: not_available` when a field does not fit (the racket never clips or invents numbers).
- [ ] Hold the racket still and tap it once, twice, three times: `TAP x1`, `TAP x2`, `TAP x3`, and no `HIT`.
- [ ] Last line: pose about 30 Hz, `SetTime -> ok`.

## 2. Mic
- [ ] Clap next to the racket: console `status` shows `clipped` and `triggers` rising.
- [ ] A soft hit into the palm that the high-g step alone misses may show `mic_confirmed`.
- [ ] Talking or shouting alone makes no `HIT`.

## 3. Exactly once
- [ ] `uv run --group bench python firmware/bench/exactly_once.py` ends with `PASS`.

## 4. Survives a reboot with no phone
- [ ] Close every BLE client. Swing into your palm 3 times. Console `status` shows `ble advertising`, hits counted.
- [ ] Unplug USB (power off), plug it in again, wait 5 s.
- [ ] `cli.py --seconds 30`: the 3 shots arrive, oldest first, each once, windows whole, `reset reason` is
      `power_on`.
- [ ] Run `cli.py` again: no shot comes back (they were acknowledged).

## 5. Honesty and diagnostics
- [ ] Console `reset-reason` prints the boot count and `crash log: empty` (no crash during the demo).
- [ ] Console `status` shows `gaps 0 ... overruns 0` after the whole demo.
- [ ] Nothing in the demo showed a made-up number: battery `not_fitted`; ball speed marked `est.`.

Known gaps, stated rather than hidden: the stroke and ball-speed rules are the old app's tuning, never re-measured
(ball speed has no ground truth); the fast-spin proof on the robot rig (task 23); forced panic/watchdog test
(task 19, HW); tap location (a later feature); and the GitHub CI workflow (foundations task 6).
