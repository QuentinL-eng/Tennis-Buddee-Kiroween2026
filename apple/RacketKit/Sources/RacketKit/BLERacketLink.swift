// Over 300 lines: one CoreBluetooth delegate holds the whole connect, handshake, restore and silence-watch
// state machine; splitting it would spread one link's state across files.
@preconcurrency import CoreBluetooth
import Foundation
import TBProtocol

/// The real racket over Bluetooth LE (APP-6). GATT layout and UUIDs come from generated `TBGatt`; every
/// notification is decoded by generated code. Handshake: subscribe, read Status, refuse a protocol major that
/// differs from ours, then send the wall clock. Reconnects by itself after an unexpected drop.
@MainActor
public final class BLERacketLink: NSObject, RacketLink {
    public private(set) var state: LinkState = .idle {
        didSet { if state != oldValue { onStateChange?(state) } }
    }
    public let isSimulated = false
    public var onPacket: ((RacketPacket) -> Void)?
    public var onStampedPacket: ((StampedPacket) -> Void)?
    public var onStateChange: ((LinkState) -> Void)?
    /// Called with the paired racket's identifier (nil after forget) so the app can store it.
    public var onPairingChange: ((UUID?) -> Void)?
    public private(set) var lastStatus: Status?

    /// Read once per notification, in the CoreBluetooth delivery callback (a `let` of a Sendable type, so the
    /// callback may read it off the main actor without waiting for it).
    private let hostClock: any HostClock
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var control: CBCharacteristic?
    private var statusChar: CBCharacteristic?
    private var shotsChar: CBCharacteristic?
    private var poseChar: CBCharacteristic?
    private var rememberedId: UUID?
    private var wantConnection = false
    private var handshakeDone = false
    private var seq: UInt8 = 0
    private var connectWatchdog: Task<Void, Never>?
    private var statusRetry: Task<Void, Never>?
    /// Seconds a connect may stay pending before the link gives up on the remembered peripheral and scans again.
    public var connectTimeout: Duration = .seconds(8)

    /// Recent Bluetooth events, newest last, for the Racket tab's diagnostics (and printed to the console).
    public private(set) var events: [String] = []
    public var onEvent: ((String) -> Void)?

    private func note(_ s: String) {
        let line = "\(Date().formatted(date: .omitted, time: .standard)) \(s)"
        events.append(line)
        if events.count > 60 { events.removeFirst(events.count - 60) }
        print("[BLE] \(line)")
        onEvent?(line)
    }

    private static let service = CBUUID(string: TBGatt.serviceUUID)

    public init(rememberedId: UUID?, hostClock: any HostClock = SystemHostClock()) {
        self.rememberedId = rememberedId
        self.hostClock = hostClock
        super.init()
    }

    public func connect() {
        note("connect requested")
        wantConnection = true
        if central == nil {
            // starts when poweredOn arrives. The restore id lets iOS relaunch the app for racket data after it
            // was closed in the background (with the bluetooth-central background mode, apple/App/project.yml).
            #if os(iOS)
            central = CBCentralManager(delegate: self, queue: .main,
                                       options: [CBCentralManagerOptionRestoreIdentifierKey: Self.restoreId])
            #else
            central = CBCentralManager(delegate: self, queue: .main)
            #endif
        } else {
            start()
        }
    }

    private static let restoreId = "com.quentinlynch.tennisbuddee.racket"

    /// The racket sends Status every second, so a connected link with nothing for this long is half-open:
    /// iOS still shows it up but no data flows. The link is then dropped and made again.
    public var silenceLimit: Duration = .seconds(6)
    private var lastPacketNs: UInt64 = 0
    private var silenceWatch: Task<Void, Never>?

    private func watchForSilence() {
        silenceWatch?.cancel()
        lastPacketNs = hostClock.nowNs()
        silenceWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self, !Task.isCancelled, self.handshakeDone, self.wantConnection else { return }
                let quietNs = self.hostClock.nowNs() &- self.lastPacketNs
                let limitNs = UInt64(self.silenceLimit.components.seconds) * 1_000_000_000
                if quietNs > limitNs {
                    self.note("no data for \(quietNs / 1_000_000_000) s while connected; reconnecting")
                    if let p = self.peripheral { self.central?.cancelPeripheralConnection(p) }
                    return  // didDisconnect reconnects
                }
            }
        }
    }

    public func disconnect() {
        note("disconnect requested")
        connectWatchdog?.cancel()
        wantConnection = false
        central?.stopScan()
        if let p = peripheral { central?.cancelPeripheralConnection(p) }
        reset()
        state = .idle
    }

    public func forget() {
        disconnect()
        rememberedId = nil
        peripheral = nil
        onPairingChange?(nil)
    }

    public func send(_ command: RacketCommand) throws {
        guard let p = peripheral, let c = control, handshakeDone else {
            throw ProtoError("ERR_NOT_CONNECTED")
        }
        seq &+= 1
        p.writeValue(Data(try command.encode(seq: seq)), for: c, type: .withResponse)
    }

    /// Ask for a fresh Status (read on the status characteristic).
    public func refreshStatus() {
        if let p = peripheral, let c = statusChar { p.readValue(for: c) }
    }

    private func start(scanOnly: Bool = false) {
        guard wantConnection, let central else { return }
        guard central.state == .poweredOn else {
            note("start: Bluetooth state \(central.state.rawValue), waiting")
            return
        }
        if !scanOnly, let id = rememberedId, let known = central.retrievePeripherals(withIdentifiers: [id]).first {
            note("start: remembered racket \(id.uuidString.prefix(8)), state \(known.state.rawValue)")
            attach(known)
            return
        }
        if let live = central.retrieveConnectedPeripherals(withServices: [Self.service]).first {
            note("start: racket already connected to this phone")
            attach(live)
            return
        }
        note("start: scanning")
        state = .scanning
        central.scanForPeripherals(withServices: [Self.service])
    }

    private func attach(_ p: CBPeripheral) {
        central?.stopScan()
        if let old = peripheral, old.identifier != p.identifier { central?.cancelPeripheralConnection(old) }
        peripheral = p
        p.delegate = self
        state = .connecting(name: p.name ?? "Racket")
        // A connect already pending or half-open on this peripheral would block a fresh one: clear it first.
        if p.state != .disconnected { central?.cancelPeripheralConnection(p) }
        note("connecting to \(p.name ?? "?") (\(p.identifier.uuidString.prefix(8)))")
        central?.connect(p)
        armWatchdog()
    }

    /// If a connect does not finish its handshake in time, cancel it and scan: the remembered peripheral may be
    /// stale, or iOS may hold a half-open link the racket has already dropped.
    private func armWatchdog() {
        connectWatchdog?.cancel()
        connectWatchdog = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: self.connectTimeout)
            guard !Task.isCancelled, self.wantConnection, !self.handshakeDone else { return }
            self.note("connect timed out after \(self.connectTimeout); scanning again")
            if let p = self.peripheral { self.central?.cancelPeripheralConnection(p) }
            self.reset()
            self.start(scanOnly: true)
        }
    }

    /// On the bench the first Status read after connecting sometimes got no reply, leaving the link stuck before
    /// the handshake. Ask again every second until a Status arrives; the watchdog still bounds the whole attempt.
    private func retryStatusRead() {
        statusRetry?.cancel()
        statusRetry = Task { [weak self] in
            for attempt in 1...6 {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled, !self.handshakeDone, let p = self.peripheral,
                      let c = self.statusChar, p.state == .connected else { return }
                self.note("no status yet, asking again (\(attempt))")
                p.readValue(for: c)
            }
        }
    }

    private func reset() {
        statusRetry?.cancel()
        silenceWatch?.cancel()
        control = nil
        statusChar = nil
        shotsChar = nil
        poseChar = nil
        handshakeDone = false
    }

    private func handle(_ data: Data, from uuid: CBUUID, at hostNs: UInt64) {
        lastPacketNs = hostNs
        let bytes = [UInt8](data)
        guard let packet = try? RacketPacket.decode(bytes) else {
            note("undecodable packet id 0x\(String(bytes.first ?? 0, radix: 16)), \(bytes.count) bytes")
            return
        }
        if case .status(let s) = packet {
            lastStatus = s
            if !handshakeDone { finishHandshake(s) }
        }
        if handshakeDone {
            onPacket?(packet)
            onStampedPacket?(StampedPacket(packet: packet, bytes: bytes, hostNs: hostNs))
        }
    }

    private func finishHandshake(_ s: Status) {
        do {
            try TBProto.checkCompatible(s)
        } catch {
            note("handshake refused: racket protocol \(s.protocolMajor), app \(TBProto.major)")
            state = .failed("Racket speaks protocol \(s.protocolMajor), app needs \(TBProto.major). Update the firmware.")
            wantConnection = false
            if let p = peripheral { central?.cancelPeripheralConnection(p) }
            return
        }
        handshakeDone = true
        connectWatchdog?.cancel()
        statusRetry?.cancel()
        if let p = peripheral {
            for c in [shotsChar, poseChar].compactMap({ $0 }) { p.setNotifyValue(true, for: c) }
        }
        note("handshake done: firmware \(s.fwMajor).\(s.fwMinor).\(s.fwPatch), protocol \(s.protocolMajor).\(s.protocolMinor)")
        state = .connected(name: peripheral?.name ?? "Racket")
        watchForSilence()
        if let id = peripheral?.identifier, id != rememberedId {
            rememberedId = id
            onPairingChange?(id)
        }
        try? send(.setTime(unixMs: UInt64(Date().timeIntervalSince1970 * 1000)))
    }
}

extension BLERacketLink: CBCentralManagerDelegate, CBPeripheralDelegate {
    nonisolated public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let s = central.state
        MainActor.assumeIsolated {
            note("Bluetooth state \(s.rawValue)")
            switch s {
            case .poweredOn: start()
            case .poweredOff: state = .bluetoothOff
            case .unauthorized: state = .unauthorized
            case .unsupported: state = .failed("Bluetooth LE is not supported on this device.")
            default: break
            }
        }
    }

    #if os(iOS)
    /// iOS relaunched the app in the background for the racket: take back the peripheral it kept.
    nonisolated public func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        // CoreBluetooth calls this on the main queue (the central's queue), so the peripheral stays there.
        nonisolated(unsafe) let restored = (dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral])?.first
        MainActor.assumeIsolated {
            note("restored by iOS\(restored.map { ": \($0.name ?? "?")" } ?? "")")
            if let p = restored {
                peripheral = p
                p.delegate = self
                if rememberedId == nil { rememberedId = p.identifier }
            }
            wantConnection = true
        }
    }
    #endif

    nonisolated public func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                           advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let rssi = RSSI.intValue
        MainActor.assumeIsolated {
            note("found \(peripheral.name ?? "?") rssi \(rssi)")
            attach(peripheral)
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            note("link up, discovering services")
            peripheral.discoverServices([Self.service])
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral,
                                           error: Error?) {
        let msg = error?.localizedDescription ?? "Could not connect."
        MainActor.assumeIsolated {
            note("connect failed: \(msg)")
            state = .failed(msg)
            if wantConnection { start(scanOnly: true) }  // try again from a fresh scan
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
                                           error: Error?) {
        let why = error?.localizedDescription ?? "no error"
        MainActor.assumeIsolated {
            note("disconnected: \(why)")
            reset()
            if wantConnection {
                state = .connecting(name: peripheral.name ?? "Racket")
                central.connect(peripheral)  // pending until the racket is back in range
                armWatchdog()
            } else {
                state = .idle
            }
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            if let error { note("service discovery error: \(error.localizedDescription)") }
            guard let svc = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
                state = .failed("This device is not a Tennis Buddee racket.")
                return
            }
            peripheral.discoverCharacteristics(nil, for: svc)
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                                       error: Error?) {
        let err = error?.localizedDescription
        MainActor.assumeIsolated {
            note("characteristics: \(service.characteristics?.count ?? 0)\(err.map { ", error \($0)" } ?? "")")
            for c in service.characteristics ?? [] {
                if c.uuid == CBUUID(string: TBGatt.controlUUID) { control = c }
                if c.uuid == CBUUID(string: TBGatt.statusUUID) { statusChar = c }
                if c.uuid == CBUUID(string: TBGatt.shotsUUID) { shotsChar = c }
                if c.uuid == CBUUID(string: TBGatt.poseUUID) { poseChar = c }
            }
            // Status first; shots and pose only after the handshake. Subscribing to shots at once let a big
            // backlog crowd out the racket's answer to the Status read (bench 2026-11-22).
            if let s = statusChar {
                peripheral.setNotifyValue(true, for: s)
                peripheral.readValue(for: s)
                retryStatusRead()
            } else {
                state = .failed("Racket has no status.")
            }
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral,
                                       didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard let error else { return }
        let m = "subscribe \(characteristic.uuid.uuidString.prefix(8)) failed: \(error.localizedDescription)"
        MainActor.assumeIsolated { note(m) }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
                                       error: Error?) {
        let hostNs = hostClock.nowNs()  // first thing: the stamp is the delivery time, not the time the main actor got to it
        if let error {
            let m = error.localizedDescription
            MainActor.assumeIsolated { note("read error: \(m)") }
        }
        guard let data = characteristic.value else { return }
        let uuid = characteristic.uuid
        MainActor.assumeIsolated { handle(data, from: uuid, at: hostNs) }
    }
}
