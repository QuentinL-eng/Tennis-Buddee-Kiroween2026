import Foundation
import Observation
import RacketKit

/// Owns the racket link (real or simulated) and everything it reports: state, status, pose, taps, raw stream.
/// Shot packets go to ShotDelivery, which saves through SessionStore before acking (APP-6, APP-8, APP-11).
@MainActor @Observable
final class RacketStore {
    private(set) var linkState: LinkState = .idle
    private(set) var status: Status?
    private(set) var orientation = Orientation()
    private(set) var lastTap: (tap: RacketTap, at: Date)?
    private(set) var lastCommandResult: String?
    private(set) var crashLogText: String?
    private(set) var simulatorError: String?
    /// Recent Bluetooth events from the real link, newest last (Racket tab, Diagnostics).
    private(set) var bluetoothLog: [String] = []

    @ObservationIgnored private var link: (any RacketLink)?
    @ObservationIgnored private var delivery: ShotDelivery?
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let persistence: Persistence
    @ObservationIgnored private let fixtures: [Data]
    /// Called with each newly saved shot.
    @ObservationIgnored var saveShot: ((Shot, Bool) throws -> Void)?
    @ObservationIgnored var onTap: ((RacketTap) -> Void)?
    /// Receives raw debug blocks while a calibration or recording runs.
    @ObservationIgnored var rawSink: ((RawBlock) -> Void)?

    init(settings: SettingsStore, persistence: Persistence, fixtures: [Data]) {
        self.settings = settings
        self.persistence = persistence
        self.fixtures = fixtures
        makeLink()
    }

    var isSimulated: Bool { settings.useSimulatedRacket }
    var isConnected: Bool { linkState.isConnected }

    var racketStatus: RacketStatus {
        let battery: BatteryReading
        switch status?.battery {
        case .notFitted?: battery = .notFitted
        case .fitted(let f)?: battery = .volts(Double(f.voltage))
        case nil: battery = .unknown
        }
        let name: String
        switch linkState {
        case .connected(let n), .connecting(let n): name = n
        default: name = isSimulated ? SimulatedRacketLink.name : "Tennis Buddee racket"
        }
        return RacketStatus(name: name, isConnected: isConnected, battery: battery, isSimulated: isSimulated)
    }

    /// The racket's Status as label/value rows for the Racket screen.
    var statusRows: [(label: String, value: String)] {
        guard let s = status else { return [] }
        let battery: String
        switch s.battery {
        case .notFitted: battery = "Not fitted"
        case .fitted(let f): battery = f.voltage.formatted(.number.precision(.fractionLength(2))) + " V"
        }
        let up = Duration.milliseconds(Int64(s.uptimeMs))
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
        return [
            ("Firmware", isSimulated ? "Simulated" : "\(s.fwMajor).\(s.fwMinor).\(s.fwPatch)"),
            ("Protocol", "\(s.protocolMajor).\(s.protocolMinor)"),
            ("Battery", battery),
            ("Motion sensor", s.imuOk ? "OK" : "Fault"),
            ("Microphone", s.micOk ? "OK" : (isSimulated ? "None (simulated)" : "Not working")),
            ("Clock set", s.timeSet ? "Yes" : "No"),
            ("Up time", up),
            ("Shots waiting", "\(Int(s.backlogRam) + Int(s.backlogFlash))"),
            ("Lost samples", "\(s.sampleGapCount)"),
            ("Last reset", "\(s.resetReason)"),
        ]
    }

    var stateText: String {
        switch linkState {
        case .idle: "Not connected"
        case .bluetoothOff: "Bluetooth is off"
        case .unauthorized: "Bluetooth permission needed (Settings > Tennis Buddee)"
        case .scanning: "Looking for your racket..."
        case .connecting(let n): "Connecting to \(n)..."
        case .connected(let n): "Connected to \(n)"
        case .failed(let why): why
        }
    }

    // MARK: Actions

    func connect() { link?.connect() }
    func disconnect() { link?.disconnect() }

    func forget() {
        link?.forget()
        status = nil
        settings.setRememberedRacketId(nil)
    }

    func useSimulated(_ on: Bool) {
        guard on != settings.useSimulatedRacket else { return }
        link?.disconnect()
        settings.setUseSimulatedRacket(on)
        status = nil
        makeLink()
        link?.connect()
    }

    /// Typed demo shots played one per swing, in order, before the recordings are used (demo footage).
    var demoScript: [CustomShot] = []

    func simulateSwing(custom: CustomShot? = nil) {
        let next = custom ?? (demoScript.isEmpty ? nil : demoScript.removeFirst())
        (link as? SimulatedRacketLink)?.swing(custom: next)
    }
    func simulateTap(_ count: Int, side: RacketTap.Side = .face) {
        (link as? SimulatedRacketLink)?.tap(TapGesture(rawValue: UInt8(count)) ?? .single,
                                            side: side == .face ? .face : side == .edge ? .edge : .unknown)
    }

    func send(_ command: RacketCommand) {
        do {
            try link?.send(command)
        } catch {
            lastCommandResult = "Not sent: racket not connected"
        }
    }

    func readCrashLog() {
        crashLogText = nil
        send(.readCrashLog)
    }

    func reboot() { send(.reboot) }

    // MARK: Link plumbing

    private func makeLink() {
        let simulated = settings.useSimulatedRacket
        let saved = persistence.savedShotIds(simulated: simulated)
        let newLink: any RacketLink
        if simulated {
            do {
                newLink = try SimulatedRacketLink(fixtures: fixtures, firstShotId: (saved.max() ?? 0) + 1)
                simulatorError = nil
            } catch {
                simulatorError = "Simulator could not load its recordings: \(error)"
                link = nil
                return
            }
        } else {
            let ble = BLERacketLink(rememberedId: settings.rememberedRacketId)
            ble.onPairingChange = { [weak self] id in self?.settings.setRememberedRacketId(id) }
            ble.onEvent = { [weak self, weak ble] _ in self?.bluetoothLog = ble?.events ?? [] }
            newLink = ble
        }
        let delivery = ShotDelivery(savedShotIds: saved, save: { [weak self] shot in
            guard let self, let save = self.saveShot else { throw CocoaError(.fileWriteUnknown) }
            try save(shot, simulated)
        }, send: { [weak newLink] cmd in try newLink?.send(cmd) })
        newLink.onStateChange = { [weak self] s in self?.linkState = s }
        newLink.onPacket = { [weak self] p in self?.handle(p) }
        self.delivery = delivery
        link = newLink
        linkState = newLink.state
    }

    private func handle(_ p: RacketPacket) {
        switch p {
        case .shotSummary, .windowChunk: delivery?.handle(p)
        case .status(let s): status = s
        case .pose(let pose) where pose.q.count == 4:
            orientation = Orientation(w: Double(pose.q[0]), x: Double(pose.q[1]), y: Double(pose.q[2]),
                                      z: Double(pose.q[3]))
        case .pose: break
        case .tap(let t):
            let tap = RacketTap(count: Int(t.gesture.rawValue),
                                side: t.side == .face ? .face : t.side == .edge ? .edge : .unknown,
                                uptimeMs: t.uptimeMs)
            lastTap = (tap, Date())
            onTap?(tap)
        case .rawBlock(let b): rawSink?(b)
        case .commandResponse(let r):
            lastCommandResult = r.result == .ok ? "Racket: OK" : "Racket refused: \(r.result)"
        case .crashLog(let c):
            switch c.entry {
            case .empty: crashLogText = "No crash recorded."
            case .record(let r):
                let task = String(decoding: r.taskName.prefix { $0 != 0 }, as: UTF8.self)
                crashLogText = "\(r.reason) in task \(task) at pc 0x\(String(r.pc, radix: 16)), boot \(r.bootCount), "
                    + "uptime \(r.uptimeMs) ms"
            }
        }
    }
}
