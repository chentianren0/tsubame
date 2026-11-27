import Foundation
import Synchronization

/// The network through URLSession. Each connection is a session of its own.
struct URLSessionNetwork: Network {
    func makeConnection(uncheckedHosts: Set<String>) -> any Connection {
        URLSessionConnection(uncheckedHosts: uncheckedHosts)
    }
}

final class URLSessionConnection: Connection {
    private let session: URLSession
    private let delegate: SessionDelegate

    init(uncheckedHosts: Set<String>) {
        delegate = SessionDelegate(uncheckedHosts: uncheckedHosts)
        session = URLSession(configuration: Self.configuration(), delegate: delegate, delegateQueue: nil)
    }

    /// Whether to accept a server's certificate without checking it:
    /// only for a server-trust challenge from one of the hosts whose certificates are not checked.
    static func skipsCheck(of space: URLProtectionSpace, uncheckedHosts: Set<String>) -> Bool {
        space.authenticationMethod == NSURLAuthenticationMethodServerTrust
            && uncheckedHosts.contains(comparableHost(space.host))
    }

    var bytesReceived: Int64 {
        delegate.bytesReceived
    }

    func download(_ address: URL) async throws -> Int {
        let task = session.dataTask(with: Self.downloadRequest(address))
        try await delegate.run(task)
        return (task.response as? HTTPURLResponse)?.statusCode ?? 0
    }

    func close() {
        // This also releases the delegate, which the session holds until it is invalidated.
        session.invalidateAndCancel()
    }

    /// The settings of every session the engine makes. Each one changes a measurement.
    static func configuration() -> URLSessionConfiguration {
        // A new ephemeral configuration for each session:
        // a default one remembers that a server offers HTTP/3, and later sessions move to it.
        let configuration = URLSessionConfiguration.ephemeral
        // A cached answer never reaches the network, and Apple's 1-byte file may be cached for a day.
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        // Over HTTP/1.1 a session could otherwise open a second connection.
        configuration.httpMaximumConnectionsPerHost = 1
        // The two loading modes treat uploads differently (issue 4), and the default may change.
        configuration.usesClassicLoadingMode = true
        return configuration
    }

    /// A request for a download.
    static func downloadRequest(_ address: URL) -> URLRequest {
        var request = URLRequest(url: address)
        // As the draft requires (section 7). URLSession counts received bytes after decoding,
        // so a compressed answer would read as a far higher speed.
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        return request
    }
}

/// Receives the events of one session.
private final class SessionDelegate: NSObject, URLSessionDataDelegate, Sendable {
    private let uncheckedHosts: Set<String>
    private let state = Mutex(State())

    private struct State {
        var bytesReceived: Int64 = 0
        var tasks: [Int: TaskState] = [:]
    }

    private enum TaskState {
        /// Someone waits for the task to end.
        case awaited(CheckedContinuation<Void, any Error>)
        /// The task ended before anyone waited for it, which only a task cancelled before it started can do.
        case ended((any Error)?)
    }

    init(uncheckedHosts: Set<String>) {
        self.uncheckedHosts = uncheckedHosts
    }

    var bytesReceived: Int64 {
        state.withLock { $0.bytesReceived }
    }

    /// Starts `task` and returns when it ends. Cancelling the calling task cancels it.
    func run(_ task: URLSessionTask) async throws {
        let id = task.taskIdentifier
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let ended: Result<Void, any Error>? = state.withLock { state in
                    if case .ended(let error) = state.tasks.removeValue(forKey: id) {
                        return error.map { .failure($0) } ?? .success(())
                    }
                    state.tasks[id] = .awaited(continuation)
                    return nil
                }
                if let ended {
                    continuation.resume(with: ended)
                } else {
                    task.resume()
                }
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if URLSessionConnection.skipsCheck(of: challenge.protectionSpace, uncheckedHosts: uncheckedHosts),
           let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        state.withLock { $0.bytesReceived += Int64(data.count) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let id = task.taskIdentifier
        let continuation: CheckedContinuation<Void, any Error>? = state.withLock { state in
            if case .awaited(let continuation) = state.tasks.removeValue(forKey: id) {
                return continuation
            }
            state.tasks[id] = .ended(error)
            return nil
        }
        continuation?.resume(with: error.map { .failure($0) } ?? .success(()))
    }
}
