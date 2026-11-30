import TBProtocol

public enum LinkState: Equatable, Sendable {
    case idle
    case bluetoothOff
    case unauthorized
    case scanning
    case connecting(name: String)
    /// Handshake done: the racket's Status was read and its protocol major matches ours.
    case connected(name: String)
    case failed(String)

    public var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}

/// A connection to a racket, real (BLE) or simulated. The app talks only to this protocol (APP-3).
@MainActor
public protocol RacketLink: AnyObject {
    var state: LinkState { get }
    var isSimulated: Bool { get }
    /// Called for every decoded packet.
    var onPacket: ((RacketPacket) -> Void)? { get set }
    /// Called for the same packets, with the bytes as received and the phone time they arrived at (CAP-16).
    var onStampedPacket: ((StampedPacket) -> Void)? { get set }
    var onStateChange: ((LinkState) -> Void)? { get set }

    func connect()
    func disconnect()
    /// Drop the remembered racket so the next connect scans again.
    func forget()
    func send(_ command: RacketCommand) throws
}
