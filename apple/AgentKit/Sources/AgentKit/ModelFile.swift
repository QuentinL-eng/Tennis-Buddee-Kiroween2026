import CryptoKit
import Foundation

/// The coach model on disk (CO-7): where it lives, and whether the file there is the pinned one.
public enum ModelFile {
    /// Application Support/Coach/<file>. Not backed up: it can always be downloaded again.
    public static var url: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Coach", isDirectory: true)
            .appendingPathComponent(CoachModelPin.file)
    }

    public static var isPresent: Bool { FileManager.default.fileExists(atPath: url.path) }

    /// SHA-256 of a file, read in 4 MiB pieces so a 0.7 GB model never sits in memory at once.
    public static func sha256(of file: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: file)
        defer { try? h.close() }
        var hasher = SHA256()
        while let chunk = try h.read(upToCount: 4 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Checks size and hash of a downloaded file, then moves it into place.
    public static func install(from downloaded: URL) throws {
        let size = (try FileManager.default.attributesOfItem(atPath: downloaded.path)[.size] as? NSNumber)?.int64Value
        guard size == CoachModelPin.bytes else {
            throw RuntimeError("The download was \(size ?? 0) bytes, not \(CoachModelPin.bytes). Try again.")
        }
        guard try sha256(of: downloaded) == CoachModelPin.sha256 else {
            throw RuntimeError("The download did not match the expected file. Try again.")
        }
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if isPresent { try FileManager.default.removeItem(at: url) }
        try FileManager.default.moveItem(at: downloaded, to: url)
        var dest = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try dest.setResourceValues(values)
    }

    public static func remove() throws {
        if isPresent { try FileManager.default.removeItem(at: url) }
    }
}
