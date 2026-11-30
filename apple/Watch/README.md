# Watch

watchOS app, drawn from the dark watch design: Home, Live session (three rings), Paused, Match scoring,
2 s shot flash with haptic (crisp tap = sweet spot, double buzz = miss), Session summary with coach tip.

The racket stays connected to the iPhone. The phone pushes a snapshot to the watch after every change
(`apple/App/Sources/Services/WatchBridge.swift`) and runs the commands the watch sends. Both sides compile
`Shared/WatchProtocol.swift`, so the message types cannot drift.

Needs the iPhone app reachable. Without HealthKit enabled the watch app sleeps when the wrist drops, and shots
show when it wakes. The tennis workout code is in `Sources/WorkoutController.swift` behind the `WORKOUT` flag;
see `apple/App/project.yml` for how to turn it on.

Not shown, because it is not measured: racket battery percent (no divider fitted).
