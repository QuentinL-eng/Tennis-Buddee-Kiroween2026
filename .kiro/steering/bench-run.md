---
inclusion: manual
---

# Bench run (on demand: `/bench-run`)

Flash the racket and walk the Phase 1 demo checklist, one section at a time, ticking only what was seen. This is the
on-demand workflow that IDE 0.x `userTriggered` hooks used to be; IDE 1.0 replaced those with manual steering.

## Rules
- Use the racket-mcp tools when the server is connected (`racket_status`, `read_crash_log`, `capture_hits`,
  `run_exactly_once`). Without it, give the user the exact command for their own Terminal; Bluetooth runs from
  the user's Terminal, USB serial from the sandbox.
- A line is ticked only from output seen in this session. Never tick from memory or from an earlier run.
- A failure stops the walk: report the section, the output, and the likely cause; fix it in a spec task, then rerun.

## Steps
1. Port: `ls /dev/cu.usbmodem*`. None: ask the user to plug the racket in; stop.
2. Flash: `cd firmware && pio run -e racket -t upload --upload-port <port>`.
3. Health: `racket_status` and `read_crash_log` (or the USB console `status` and `reset-reason`): `gaps 0`,
   `mic check 0`, crash log empty. Record the boot count.
4. Walk each section of the checklist below, in order. Sections 1-4 need a person at the racket: say exactly what
   to do (how many palm swings, taps, unplug), then read the result.
5. End: `status` again (`gaps 0 ... overruns 0` after the whole demo), and summarise ticked / not ticked with the
   evidence line for each.

## Checklist
#[[file:firmware/bench/DEMO.md]]
