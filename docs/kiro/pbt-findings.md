# Property-based test findings

Bugs a Hypothesis property found that the unit tests missed (KW-19): property, shrunk counterexample, cause, and the
fix or "open".

| Date | Property | Shrunk counterexample | Cause | Fix |
|---|---|---|---|---|
| 2026-11-12 | #1 firmware P2 (FW-8, FW-9): sample index = true slot, gaps = missing samples, also after a FIFO overrun. `firmware/host/pbt/test_sampling_props.py::test_indices_match_true_slots_after_overrun` | 175 ms of samples, one read stall of 167 ms (FIFO overflows once), any word order, nothing else dropped. True slot 5 is pushed as index 144, and all 170 later samples are 139 ahead. 1 sample was really missing; 140 gaps were counted. | `sampling_feed`'s overrun path places the n words it was given as the newest n/3 samples (`first = now_index + 1 - n/3`). But `lsm_fifo_read` takes at most 96 words, the oldest in a FIFO of up to 511. So after an overrun with a full FIFO, the index jumps ahead by about (level - 96)/3, and stays there: every later timestamp, window time and mic-to-IMU match is shifted. The unit test `test_overrun_places_the_batch_by_the_clock` feeds the whole FIFO in one read, the one case where n/3 is right. | **Open.** Firmware code is frozen for this workstream. Proposed fix: return the FIFO level from `lsm_fifo_read` and place the batch by level, not by n (or drain the FIFO fully after an overrun). The test is `xfail(strict=True)`, so it fails the build as soon as the fix lands, and the mark is removed then. Bench relevance: before erase pacing (ADR 0010) the racket logged 15 overruns in one session. |
