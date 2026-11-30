import Foundation
import HealthKit

/// Runs a tennis workout while a session is on. The workout keeps the app awake with the wrist down (so the
/// shot taps still reach the wrist) and saves heart rate and energy to Health. It follows the phone's session:
/// it never decides when a session starts or ends.
@MainActor
final class WorkoutController: NSObject, HKWorkoutSessionDelegate {
    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var starting = false

    /// Brings the workout in line with the phone's session.
    func follow(recording: Bool, paused: Bool) {
        if recording {
            if session == nil, !starting {
                starting = true
                Task { await begin(); starting = false }
            } else if let session {
                if paused, session.state == .running { session.pause() }
                if !paused, session.state == .paused { session.resume() }
            }
        } else if session != nil {
            Task { await end() }
        }
    }

    private func begin() async {
        #if WORKOUT
        await startWorkout()
        #endif
    }

    #if WORKOUT
    private func startWorkout() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let share: Set<HKSampleType> = [HKObjectType.workoutType()]
        let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]
        do {
            try await store.requestAuthorization(toShare: share, read: read)
            let config = HKWorkoutConfiguration()
            config.activityType = .tennis
            config.locationType = .outdoor
            let s = try HKWorkoutSession(healthStore: store, configuration: config)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: config)
            s.delegate = self
            session = s
            builder = b
            let now = Date()
            s.startActivity(with: now)
            try await b.beginCollection(at: now)
        } catch {
            // Without Health access the session still works; only the wrist stays awake less.
            session = nil
            builder = nil
        }
    }
    #endif

    private func end() async {
        guard let s = session, let b = builder else { return }
        session = nil
        builder = nil
        s.end()
        do {
            try await b.endCollection(at: Date())
            _ = try await b.finishWorkout()
        } catch {
            b.discardWorkout()
        }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) {}

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {}
}
