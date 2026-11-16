# App (Phase 2): design

DRAFT, waiting for approval together with `requirements.md`.

## Packages
```
Package.swift (root)
  CCore, TBCore, TBProtocol          existing
  RacketKit   apple/RacketKit        new: link, simulated racket, recording, replay
apple/App/project.yml                xcodegen spec -> TennisBuddee.xcodeproj (generated, gitignored)
```
RacketKit depends on TBCore and TBProtocol only. App depends on RacketKit. AgentKit is not added until Phase 3.

## RacketKit
| Type | Job | Reqs |
|---|---|---|
| `RacketLink` (protocol) | connect, packets in, commands out | APP-6 |
| `BLERacketLink` | CoreBluetooth, MTU, handshake via TBProtocol | APP-6 |
| `SimulatedRacketLink` | replays a fixture or synthesises swings through TBCore, emits real packets | APP-3, APP-8 |
| `ShotAssembler` | summary + 56 window chunks -> `Shot`, re-request missing chunks, dedupe by shot ID | APP-11 |
| `OTAUploader` | image chunks, progress, result | APP-9 |
| `Recorder` | raw debug stream + manifest | APP-17 |

All decoding goes through generated `TBProtocol`. No maths in RacketKit: orientation, swing film and metrics
come from `TBCore`.

## App layers (views -> stores -> services)
| Store | Job |
|---|---|
| `RacketStore` | link state, status, pairing, calibration |
| `SessionStore` | current session, live shots, ack after save |
| `HistoryStore` | sessions list, rename, delete |
| `MatchStore` | score state machine (in RacketKit, pure), undo, speech |
| `PlayerStore` | players |
| `InsightsStore` | trend numbers computed in code |
| `SettingsStore` | the one typed settings store |

Services: `Persistence` (SwiftData + CloudKit container), `Speech` (AVSpeechSynthesizer).
Stores get services by init injection; views get stores from the environment.

## Navigation
One `Router` per tab holding a typed path. Home's closures call the router, so a Home button can switch tab and
push a screen (APP-4).

## Testing
| Test | Proves |
|---|---|
| Swift Testing on RacketKit with fixtures | assembler, dedupe, ack, simulated link packets equal firmware vectors |
| Swift Testing on stores with in-memory SwiftData | APP-5, APP-11, APP-12, APP-13, APP-14, APP-15 |
| XCUITest "tap everything" on simulator, simulated racket | APP-2, APP-4 |
| Bench on phone with real racket (Quentin) | APP-6, APP-7, APP-9, APP-10 |

## Build notes
- `#Preview` macros fail under the agent sandbox (plugin server). Previews stay in source; agent builds pass
  `-skipMacroValidation` or build from Xcode. To be confirmed in task 1.
- Bundle ID `com.quentinlynch.tennisbuddee`, team from Xcode's account (currently `3KJ46YFZM9`).
