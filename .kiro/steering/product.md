---
inclusion: always
---

# Product: Tennis Buddee

A smart tennis racket system. A sensor board in the racket handle measures every swing and hit. Shots are computed **on the racket**, sent to an iPhone/Mac/Watch app, and explained by a **local** AI coach. No cloud models.

## Who it is for
- Club and recreational players who want per-shot feedback (speed, spin, sweet-spot hit or not).
- Coaches reviewing a player's sessions.
- Builders and hackathon judges: everything must work with a **simulated racket** and fixture replay, no hardware needed.

## Hardware (fixed)
Seeed XIAO ESP32-C3, ST LSM6DSV320X IMU (I2C 0x6A), INMP441 I2S mic, 1S LiPo with power button. Details and pins: see `tech.md`.

## Features
Firmware: 1 kHz sampling; on-racket hit detection (high-g jump, mic-triggered with high-g confirm); shot summary (stroke, spin type, swing speed, ball speed and spin estimates, face angle, swing path, impact location, saturation flags); int8 sweet-spot audio model; tap gestures; ~30 Hz orientation stream; acked delivery of summary + 448-sample window; RAM + flash backlog; set-time; shot-config command; status; OTA; raw debug stream; diag console.

Apple apps (iPhone + Mac, watchOS): Live, History (session -> summary -> shot detail with swing film), Insights, Racket (connection, calibration, recorder, simulated racket, firmware update), Players, Match (scoring, announcer, tap gestures), Coach (local AI), Social (Sign in with Apple, Supabase sharing, never required), Sync (SwiftData + private CloudKit), Watch, Glasses HUD (behind a build flag).

Web: browser emulator (three.js + `core` as WASM) and a small local agent proxy.

Agent tooling: single-source tool schemas, dataset generator, eval harness, LoRA fine-tune + GGUF export.

ML/data: sweet-spot audio model, shot-type and speed models, data collection tools, optional robot rig (`rig/`, built last, isolated).

## Local AI
Default model: Liquid AI LFM2.5 (about 1.2B instruct; smallest passing variant wins). The model picks tools, fills arguments and writes short prose. It never produces a number. Code enforces this.

## Out of scope
All cloud hosting and inference (Baseten, Modal, hosted GPU, Cloudflare worker, cloud proxy, "Muse", any hosted assistant), any cloud fallback, Remotion marketing video tooling, compatibility with the old firmware or old protocol.

## Phases
0 Foundations, 1 Racket firmware, 2 App core, 3 Local coach, 4 Everything else, 5 Ground-truth tooling. Each ends with a runnable demo.
