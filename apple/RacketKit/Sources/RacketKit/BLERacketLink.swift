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
    public var onStateChange: ((LinkState) -> Void)?
    /// Called with the paired racket's identifier (nil after forget) so the app can store it.
    public var onPairingChange: ((UUID?) -> Void)?
    public private(set) var lastStatus: Status?

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var control: CBCharacteristic?
    private var statusChar: CBCharacteristic?
    private var rememberedId: UUID?
    private var wantConnection = false
    private var handshakeDone = false
    private var seq: UInt8 = 0

    private static let service = CBUUID(string: TBGatt.serviceUUID)
    private static let notifyChars = [TBGatt.shotsUUID, TBGatt.statusUUID, TBGatt.poseUUID].map { CBUUID(string: $0) }

    public init(rememberedId: UUID?) {
        self.rememberedId = rememberedId
        super.init()
    }

    public func connect() {
        wantConnection = true
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)  // starts when poweredOn arrives
        } else {
            start()
        }
    }

    public func disconnect() {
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

    private func start() {
        guard wantConnection, let central, central.state == .poweredOn else { return }
        if let id = rememberedId, let known = central.retrievePeripherals(withIdentifiers: [id]).first {
            attach(known)
            return
        }
        if let live = central.retrieveConnectedPeripherals(withServices: [Self.service]).first {
            attach(live)
            return
        }
        state = .scanning
        central.scanForPeripherals(withServices: [Self.service])
    }

    private func attach(_ p: CBPeripheral) {
        central?.stopScan()
        peripheral = p
        p.delegate = self
        state = .connecting(name: p.name ?? "Racket")
        central?.connect(p)
    }

    private func reset() {
        control = nil
        statusChar = nil
        handshakeDone = false
    }

    private func handle(_ data: Data, from uuid: CBUUID) {
        guard let packet = try? RacketPacket.decode([UInt8](data)) else { return }
        if case .status(let s) = packet {
            lastStatus = s
            if !handshakeDone { finishHandshake(s) }
        }
        if handshakeDone { onPacket?(packet) }
    }

    private func finishHandshake(_ s: Status) {
        do {
            try TBProto.checkCompatible(s)
        } catch {
            state = .failed("Racket speaks protocol \(s.protocolMajor), app needs \(TBProto.major). Update the firmware.")
            wantConnection = false
            if let p = peripheral { central?.cancelPeripheralConnection(p) }
            return
        }
        handshakeDone = true
        state = .connected(name: peripheral?.name ?? "Racket")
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
            switch s {
            case .poweredOn: start()
            case .poweredOff: state = .bluetoothOff
            case .unauthorized: state = .unauthorized
            case .unsupported: state = .failed("Bluetooth LE is not supported on this device.")
            default: break
            }
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                           advertisementData: [String: Any], rssi RSSI: NSNumber) {
        MainActor.assumeIsolated { attach(peripheral) }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated { peripheral.discoverServices([Self.service]) }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral,
                                           error: Error?) {
        let msg = error?.localizedDescription ?? "Could not connect."
        MainActor.assumeIsolated { state = .failed(msg) }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
                                           error: Error?) {
        MainActor.assumeIsolated {
            reset()
            if wantConnection {
                state = .connecting(name: peripheral.name ?? "Racket")
                central.connect(peripheral)  // pending until the racket is back in range
            } else {
                state = .idle
            }
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            guard let svc = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
                state = .failed("This device is not a Tennis Buddee racket.")
                return
            }
            peripheral.discoverCharacteristics(nil, for: svc)
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                                       error: Error?) {
        MainActor.assumeIsolated {
            for c in service.characteristics ?? [] {
                if c.uuid == CBUUID(string: TBGatt.controlUUID) { control = c }
                if c.uuid == CBUUID(string: TBGatt.statusUUID) { statusChar = c }
                if Self.notifyChars.contains(c.uuid) { peripheral.setNotifyValue(true, for: c) }
            }
            if let s = statusChar { peripheral.readValue(for: s) } else { state = .failed("Racket has no status.") }
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
                                       error: Error?) {
        guard let data = characteristic.value else { return }
        let uuid = characteristic.uuid
        MainActor.assumeIsolated { handle(data, from: uuid) }
    }
}
