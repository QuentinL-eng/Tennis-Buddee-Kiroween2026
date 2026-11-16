# 0010. Fast-spin reboot not reproduced; the sample loss found instead came from flash erases and startup

Status: accepted (2026-11-12), firmware task 23. Verified on the racket (MAC ac:27:6e:fa:e3:5c).

## Context
The old racket rebooted when spun fast (Q-FW2). The cause was never confirmed; the suspect is a loose battery or
supply wire browning out. A firmware fault (panic, watchdog) was the other candidate.

## What the bench showed
- USB power, `spin_test.py`: about 5 min of hand spinning, no reboot, gaps +0, overruns +0.
- Battery power, about 6 min of hard spins, swings and palm hits: no reboot (boot count unchanged, crash log empty).
  So neither a firmware fault nor a brown-out showed on this build and this battery wiring.
- The run did show sample loss: 4 gap samples, 2 FIFO overruns, worst FIFO read 47.9 ms. New diag counters
  (`status`: last loss time, flash erase count, last erase time, worst erase) traced it to two causes:
  1. Flash erases. After a reboot spilled 5 shots to flash and they were acknowledged, the backlog erased 36 sectors
     one per 5 ms link loop. Each erase stalls everything running from flash (cache off, up to 25 ms measured); the
     sampling task catches up at most 32 samples per 4 ms drain, so it fell behind until the FIFO overran
     (224 gap samples; last loss 37 ms after the last erase).
  2. Startup. The FIFO fills from `lsm_init` while startup runs (backlog flash scan, BLE), and overflowed before the
     sampling task's first read: 4 gap samples and 2 overruns at about 0.3 s, on every boot.

## Decision
- Erases are spaced at least 100 ms apart (`ERASE_GAP_MS`, `link_task.c`); page writes are not paced.
- The sampling task empties the FIFO once before its first counted read: words from before the stream starts are not
  samples, so they are dropped rather than counted as a gap.
- The spin fault stays open as a hardware item: the 10-minute battery run and the robot-rig run remain the proof.

## Consequences
After both changes: 38 erases with 0 gaps, boots with 0 gaps, worst FIFO read 4.2 ms (was 15.7 ms at boot).
Clearing a full flash backlog now takes at least 100 ms per sector (136 slots x 2 sectors: under 30 s worst case),
which only delays when acknowledged slots become free again (`flash_free`). Not yet measured: a spill while
erases are still pending.
