# Tennis Buddee 🎾👻

**A smart tennis racket and a coach in your pocket.** A small sensor inside the handle of your own racket reads
every swing. Your iPhone shows the stroke, swing speed and where you hit the strings, live. A coach that runs
on the phone (no internet needed) tells you what to fix. A **Drill of the Day** with streaks and shareable result
cards turns solo practice into a daily game.

Built for **Kiroween 2026** (Frankenstein category) with [Kiro](https://kiro.dev).

- 🌐 Website: <https://tennisbuddy.net/>
- 🕹️ Try it in your browser (no hardware): <https://tennisbuddy.net/emulator>
- 📱 iPhone beta: TestFlight (link in our Devpost submission)

---

## What it does

| | |
|---|---|
| **Live shot tracking** | Stroke type (forehand, backhand, serve, volley), spin (flat, topspin, slice), swing speed and hit spot on the strings, shown live on the Live screen with a 3D racket. |
| **On-device coach** | A small language model (LFM2.5 1.2B) runs on the iPhone. It reads your stats through typed tools, and the app fills in every number, so the coach can't make up a statistic. |
| **Drills** | 3-second countdown, sets, rest with Skip, and a clear result: Passed, Not passed, or No data. |
| **Drill of the Day** | Everyone gets the same drill each day. Complete it to build a 🔥 streak, earn a ⭐ when you pass, and share a result card with your week as ⭐ / ✓ / ·. |
| **Personal bests & recaps** | Longest session, best sweet-spot rate, and session streaks on Insights. A shareable recap card after every session. |
| **Match, Watch & Live Activity** | Score a match by tapping the racket handle. Watch app and Lock Screen Live Activity. |
| **Works with no hardware** | A simulated racket replays real recorded swings, so every screen works in the simulator or the browser emulator. |
| **100% offline** | No account and no cloud needed. Data stays on the device (SwiftData). |

## The Frankenstein stack

One repo stitches together pieces that normally never meet:

- **Firmware (C, ESP-IDF)** on a Seeed XIAO ESP32-C3 with an ST LSM6DSV320X IMU and an INMP441 microphone in the
  racket handle, with crash-safe flash backlog and exactly-once Bluetooth delivery.
- **One C11 core** for shot detection and analysis, compiled for the racket, the iPhone (Swift), Python tools and
  the browser (WebAssembly). Golden replay logs check that all of them give bit-identical results.
- **One protocol** defined in YAML (`protocol/racket.proto.yaml`) and generated for C, Swift, Python and TypeScript.
- **SwiftUI app** for iPhone and Mac, a watchOS app, and a Live Activity.
- **On-device AI coach**: llama.cpp running LFM2.5 1.2B, with tool schemas generated from `agent/tools.yaml`.
- **Browser emulator**: three.js and the core compiled to WebAssembly.

## Try it

### 1. In the browser (fastest)
Open <https://tennisbuddy.net/emulator>.

### 2. In the iOS simulator (no racket needed)
Requirements: a Mac with Xcode (iOS 18 SDK or newer) and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`).

```bash
git clone https://github.com/QuentinL-eng/Tennis-Buddee-Kiroween2026.git
cd Tennis-Buddee-Kiroween2026
make app-project                      # generates apple/App/TennisBuddee.xcodeproj
open apple/App/TennisBuddee.xcodeproj
```

In Xcode, pick the **TennisBuddeeDev** scheme and any iPhone simulator, then press **Run**. In the app:

1. **Settings → Racket → Use simulated racket** (on by default in a fresh install). It plays recorded swings.
2. **Home → Drill of the Day → Start**, then tap **Simulate a swing** on the Live screen.
3. Tap **End drill** to see the share card, or **Finish & save** for the session recap.

Tip: add the launch argument `-uitest-daily` (Product → Scheme → Edit Scheme → Run → Arguments) to make the daily
challenge need only 2 counted hits, so you can see a pass quickly.

The on-device coach needs a real iPhone (llama.cpp ships no simulator build). Everything else works in the
simulator.

### 3. On an iPhone
Use the **TennisBuddee** scheme with your own signing team (Signing & Capabilities), or install the TestFlight
beta. The app needs iOS 18 or newer.

### Tests
```bash
make app-test APP_SIM="iPhone 17"     # app unit tests (use any simulator name you have installed)
make app-uitest APP_SIM="iPhone 17"   # UI tests: taps every screen with the simulated racket
make ci                               # core, protocol, replay, firmware host tests and checks
```

## How we used Kiro

Everything here was built spec-first in Kiro. The full evidence log is in [`docs/kiro/USAGE.md`](docs/kiro/USAGE.md).

- **12 specs** in [`.kiro/specs/`](.kiro/specs/): foundations, protocol, core, firmware, capture, app, coach
  (v1–v3), drills-recap, daily-challenge and kiro-workflow. Each has EARS requirements with IDs, a design and
  small tasks that name their requirements and tests.
- **9 steering files** in [`.kiro/steering/`](.kiro/steering/): always-on project rules, plus files that load only
  when their folder is in play. Hardware facts are references to the source files, never copies.
- **6 hooks** in [`.kiro/hooks/`](.kiro/hooks/). For example, `golden-guard` blocks any agent edit to a golden
  replay file unless the prompt asked for it, and `stop-test-commit` runs the tests for the changed files and
  commits when they pass.
- **3 custom agents** in [`.kiro/agents/`](.kiro/agents/): a read-only firmware reviewer, a fixture curator and an
  eval runner.
- **MCP**: a `racket` MCP server ([`tools/racket_mcp`](tools/racket_mcp)) lets Kiro talk to the real racket
  (status, crash log, capture).
- **Property-based testing**: 4 firmware bugs the unit tests missed, found by Hypothesis properties. See
  [`docs/kiro/pbt-findings.md`](docs/kiro/pbt-findings.md).
- **Spec-driven vs vibe coding**: compared with counted numbers against our earlier prototype in
  [`docs/kiro/USAGE.md`](docs/kiro/USAGE.md).

## Repo layout

| Folder | What's in it |
|---|---|
| `.kiro/` | Specs, steering, hooks, custom agents and MCP settings |
| `firmware/` | Racket firmware (ESP-IDF, C) and host tests |
| `core/` | Shared C11 shot detection and analysis, with Swift and Python bindings and a WebAssembly build |
| `protocol/` | Racket ↔ app protocol (YAML) and generated code |
| `apple/` | iPhone/Mac app, watch app, Live Activity, RacketKit and AgentKit Swift packages |
| `agent/` | Coach tools, tips, levels, evals and training data |
| `web/` | Browser emulator |
| `replay/`, `fixtures/` | Recorded swings and golden replay checks |
| `ml/`, `rig/`, `tools/`, `docs/` | ML tools, test rig, dev scripts, ADRs and Kiro docs |

## About this project

Tennis Buddee is a ground-up rebuild started on November 12, 2026, during the Kiroween submission period. All code
in this repo was written for Kiroween. An earlier vibe-coded prototype served only as a behaviour reference. We
reused its app icon, 3D racket model and some sensor-tuning constants, and used it as the baseline for our
spec-driven vs vibe-coding comparison.

Team: Quentin Lynch and Khushi Chadha.

## License

[MIT](LICENSE)
