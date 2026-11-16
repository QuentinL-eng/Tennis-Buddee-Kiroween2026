# App (Phase 2): requirements

DRAFT, waiting for Quentin's approval. Nothing is built from this until it is approved.

Goal: every button in the iPhone/Mac app does a real thing. Feature list taken from the old app
(`QuentinL-eng/AMD-Lemonade-Smart-Racket`, `apple/`). The old app is a reference for behaviour only; its
code is not copied (principles 1, 2, 8).

## What changes from the old app
| Old app | New app | Why |
|---|---|---|
| `ShotAnalyzer.swift`, `ShotMetrics.swift`, `SweetSpotCheck.swift` in Swift | Swift wrapper over `core/` (TBCore) | one implementation per algorithm |
| hand-written `Protocol.swift` | `protocol/generated/swift/TBProtocol` | one wire protocol source |
| Muse / Baseten cloud coach (`MuseScreen.swift`) | local coach (Phase 3) | no cloud models |
| Sign in with Google | Sign in with Apple | product rule |
| `AppModel.swift` (678 lines) | small stores per feature | no god objects |
| JSON + `UserDefaults` | SwiftData + one settings store | one home for persistence |

## Shell
**APP-1 Tabs**
THE APP SHALL show tabs Home, Live, Match, Insights and Racket, and every tab SHALL open a working screen.

**APP-2 No dead buttons**
THE APP SHALL have no button, link or row that does nothing. A UI test SHALL tap every control on every screen
and assert that each one changes state, navigates or shows a sheet.

**APP-3 Works without hardware**
WHEN no racket is paired, THE APP SHALL offer the simulated racket, and every screen SHALL work with it.

## Home (Figma screen, already on `main`)
**APP-4 Home buttons**
Start session SHALL open Live and start recording. Profile SHALL open Players. View insights SHALL open Insights.
See all SHALL open History. A session row SHALL open that session's detail.

**APP-5 Home data**
THE APP SHALL fill Home from stored sessions and the racket link, replacing `PlaceholderData`.

## Racket
**APP-6 Connect**
THE APP SHALL scan, connect, run the version handshake, show status (battery "not fitted" when it is), and
reconnect after a drop. Forget this racket SHALL remove the pairing.

**APP-7 Calibration**
Calibrate racket and Calibrate taps SHALL run their guided flows and save the result (Start, Skip, Redo, Done).

**APP-8 Simulated racket**
THE APP SHALL provide a simulated racket that sends the same generated packets as the firmware.

**APP-9 Firmware update**
Install and Install from file SHALL send an OTA image and show progress and the result.

## Live and History
**APP-10 Live**
THE APP SHALL show each shot as it arrives (stroke, spin, speeds, sweet spot), with the 3D racket at ~30 Hz and
a Recenter button.

**APP-11 Acked delivery**
THE APP SHALL ack each shot only after it is saved, and SHALL drop duplicates by shot ID.

**APP-12 History**
THE APP SHALL list sessions, open session summary, open shot detail with the swing film and Replay,
and SHALL support Rename session and delete.

## Match
**APP-13 Scoring**
THE APP SHALL keep tennis score (I won, They won, Undo last point, End match), from buttons and tap gestures,
with spoken score.

**APP-14 Players**
Add player and Delete player SHALL work; a match SHALL record who played.

## Insights
**APP-15 Insights**
THE APP SHALL chart trends from stored shots, with every number computed in code.

## Data
**APP-16 Storage**
Sessions and shots SHALL be stored in SwiftData with private CloudKit sync; settings in one typed store.

**APP-17 Self-describing recordings**
Record my racket stats SHALL save a recording with a full manifest (principle 6).

## Not in this phase (later, each needs its own approval)
Coach / Racket agent (Phase 3, local model). Social, friends, shared sessions, Scout (Phase 4). Watch app and
Glasses HUD (Phase 4). What-if, practice plans, memory, review queue (Phase 3, they depend on the coach).
Until then these tabs and buttons are not shown, so APP-2 holds.
