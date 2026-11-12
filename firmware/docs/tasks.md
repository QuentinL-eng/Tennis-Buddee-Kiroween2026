# Racket firmware tasks (FW-33, FW-9; firmware task 22)

Measured on the racket (XIAO ESP32-C3, firmware 2.0.0, ESP-IDF 6.1.0) on 2026-11-11, racket lying still,
after 1-3 minutes of streaming, from the diag console `status` command. Stack figures are FreeRTOS high-water
marks: the least free stack the task has had since boot. Re-measure after swinging (task 24 demo) and after the
BLE link lands (task 17); the table below is the contract `tools/check_task_doc.py` holds a live racket to.

The table is machine-read: `tools/check_task_doc.py` parses the rows between the markers.

<!-- task-table -->
| Task | Priority | Stack bytes | Min free bytes | Measured free bytes | Budget | Measured |
|---|---|---|---|---|---|---|
| sampling | 24 | 3072 | 1024 | 2344 | FIFO read every 4 ms, < 4 ms wall | 3.7-4.2 ms worst read |
| pipeline | 20 | 4096 | 1024 | 3236 | 64 samples < 64 ms | 3.3 ms worst step |
| audio | 10 | 4096 | 1024 | 3248 | per 5 ms frame < 5 ms | not measured |
| console | 2 | 4096 | 1024 | 3000 | none | |
| main | 1 | 3584 | 512 | 1468 | none (1 s heartbeat) | |
<!-- /task-table -->

Notes
- Priorities are the ones `main.c` passes (`PRIO_*`); sampling is the highest application task, below the ESP-IDF
  system tasks.
- The sampling read is wall time and almost all of it is the I2C transfer, during which the task blocks and the
  CPU is free. At 400 kHz, reading 4 samples (12 FIFO words of 7 bytes plus status) takes about 3.7 ms of each
  4 ms period: the bus is nearly full. The FIFO holds ~70 ms, so a slow read delays samples but does not lose
  them (overruns stay 0 and are counted if not). Faster I2C (RK_I2C_HZ 800 kHz) would leave head-room; it needs a
  bench check of the pull-ups first.
- Pipeline: about 50 us per sample (orientation, impact detector, history), about 5% of the CPU at 1 kHz.
- Min free bytes is the margin the check demands; a task under it fails `tools/check_task_doc.py` and its stack
  must grow (and this table be updated) before release.
