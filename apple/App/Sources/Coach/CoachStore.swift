import AgentKit
import Foundation
import Observation
#if canImport(AgentKitLlama)
import AgentKitLlama
#endif

/// The coach chat and its model (CO-1, CO-5, CO-7). The model is downloaded once and checked against its pinned
/// SHA-256; a local server can be used instead.
@MainActor @Observable
final class CoachStore {
    enum ModelState: Equatable {
        case missing
        case downloading(Double)
        case checking
        case loading
        case ready(String)
        case failed(String)
    }

    struct Message: Identifiable, Equatable {
        enum Role { case player, coach }
        let id = UUID()
        let role: Role
        let text: String
        var cards: [CoachCard] = []
        var note: String?
    }

    private(set) var state: ModelState = .missing
    private(set) var messages: [Message] = []
    private(set) var thinking = false

    @ObservationIgnored private let tools: CoachTools
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private var engine: CoachEngine?
    @ObservationIgnored private var downloader: ModelDownloader?
    @ObservationIgnored private var asking: Task<Void, Never>?

    init(tools: CoachTools, settings: SettingsStore) {
        self.tools = tools
        self.settings = settings
        refreshState()
    }

    static let modelSize = ByteCountFormatter.string(fromByteCount: CoachModelPin.bytes, countStyle: .file)

    /// Whether this build can run the model on the device (simulator test builds cannot).
    static var canRunOnDevice: Bool {
        #if canImport(AgentKitLlama)
        true
        #else
        false
        #endif
    }

    var isReady: Bool { if case .ready = state { true } else { false } }

    /// The Insights card's advice for a stroke: the coach's own tip, change and steps (CV-8).
    func advice(for filter: StrokeLab.Filter) -> Advice? { tools.advice(for: filter) }

    func refreshState() {
        engine = nil
        if let server = settings.coachServer {
            engine = CoachEngine(runtime: ServerRuntime(baseURL: server), tools: tools)
            state = .ready("Local server · \(server.host ?? server.absoluteString)")
        } else if ModelFile.isPresent {
            state = .ready("On this device · \(CoachModelPin.name)")
        } else if case .downloading = state {
        } else {
            state = .missing
        }
    }

    // MARK: Model file

    func download() {
        guard downloader == nil, let url = URL(string: CoachModelPin.url) else { return }
        state = .downloading(0)
        let d = ModelDownloader(url: url) { [weak self] p in
            Task { @MainActor in if case .downloading = self?.state { self?.state = .downloading(p) } }
        } done: { [weak self] result in
            Task { @MainActor in self?.finishDownload(result) }
        }
        downloader = d
        d.start()
    }

    func cancelDownload() {
        downloader?.cancel()
        downloader = nil
        state = .missing
    }

    private func finishDownload(_ result: Result<URL, Error>) {
        downloader = nil
        switch result {
        case .failure(let e):
            state = .failed("Download failed: \(e.localizedDescription)")
        case .success(let file):
            state = .checking
            Task.detached(priority: .userInitiated) {
                let outcome: Result<Void, Error> = Result { try ModelFile.install(from: file) }
                await MainActor.run {
                    switch outcome {
                    case .success: self.refreshState()
                    case .failure(let e): self.state = .failed("\(e)")
                    }
                }
            }
        }
    }

    func deleteModel() {
        try? ModelFile.remove()
        engine = nil
        refreshState()
    }

    func useServer(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespaces)
        settings.setCoachServer(t.isEmpty ? nil : URL(string: t.hasPrefix("http") ? t : "http://\(t)"))
        refreshState()
    }

    // MARK: Chat

    func ask(_ question: String) {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !thinking else { return }
        messages.append(Message(role: .player, text: q))
        thinking = true
        asking = Task {
            defer { thinking = false }
            do {
                let engine = try await readyEngine()
                let history = messages.dropLast().suffix(4).map {
                    ChatMessage($0.role == .player ? .user : .assistant, $0.text)
                }
                let reply = try await engine.ask(q, history: Array(history), level: settings.playerLevel)
                messages.append(Message(role: .coach, text: reply.text, cards: reply.cards,
                                        note: reply.trace.usedFallbackText ? "Written by the app" : nil))
            } catch is CancellationError {
            } catch {
                messages.append(Message(role: .coach, text: "\(error)", note: "Coach error"))
            }
        }
    }

    func clear() {
        asking?.cancel()
        messages = []
    }

    private func readyEngine() async throws -> CoachEngine {
        if let engine { return engine }
        #if canImport(AgentKitLlama)
        guard ModelFile.isPresent else { throw RuntimeError("Download the coach first.") }
        state = .loading
        let path = ModelFile.url.path
        let runtime = try await Task.detached(priority: .userInitiated) { try LlamaRuntime(modelPath: path) }.value
        let e = CoachEngine(runtime: runtime, tools: tools)
        engine = e
        state = .ready("On this device · \(CoachModelPin.name)")
        return e
        #else
        throw RuntimeError("This build has no on-device coach. Set a local server in Settings > Coach.")
        #endif
    }
}

/// One background-friendly download with progress (URLSession delegate).
final class ModelDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let url: URL
    private let progress: @Sendable (Double) -> Void
    private let done: @Sendable (Result<URL, Error>) -> Void
    private var session: URLSession?

    init(url: URL, progress: @escaping @Sendable (Double) -> Void, done: @escaping @Sendable (Result<URL, Error>) -> Void) {
        self.url = url
        self.progress = progress
        self.done = done
    }

    func start() {
        let s = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        session = s
        s.downloadTask(with: url).resume()
    }

    func cancel() { session?.invalidateAndCancel() }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : CoachModelPin.bytes
        progress(min(1, Double(totalBytesWritten) / Double(total)))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // the temp file is deleted when this returns: move it somewhere we own first
        let keep = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".gguf")
        do {
            try FileManager.default.moveItem(at: location, to: keep)
            done(.success(keep))
        } catch {
            done(.failure(error))
        }
        session.finishTasksAndInvalidate()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error, (error as NSError).code != NSURLErrorCancelled { done(.failure(error)) }
    }
}
