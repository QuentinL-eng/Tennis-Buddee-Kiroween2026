# /bench-run dry walk, 2026-11-12

Steps 1-3 of `.kiro/steering/bench-run.md`, run by the agent.

- Step 1: `ls /dev/cu.usbmodem*` -> `no matches found`. The racket was unplugged (the user was preparing the bench
  demo). Per the procedure the walk stops here and asks for the racket.
- Not reached: flash, health, checklist sections.

The full walk runs when the user types `/bench-run` with the racket plugged in. The last health read before this
walk, on the same firmware (boot 35, after the erase-pacing and startup-FIFO fixes): `gaps 0 (partial 0,
overruns 0)`, worst read 4.2 ms, crash log empty.
