import Foundation
import Synchronization

/// One connection to a server: a URLSession of its own, and everything URLSession that the engine does.
///
/// It makes two kinds of request. A load request is a download of a large answer, or an upload of a body sized to take
/// about a quarter of a second. Once a connection carries load, it starts the next load request as soon as one ends
/// without an error, until a request fails or the connection is closed. A small request moves almost nothing, and is
/// timed.
///
/// The connection is the delegate of each task it makes. Its session has no delegate of its own, so the session's
/// challenges about the server's certificate come to the task's delegate too.
final class Connection: NSObject, URLSessionDataDelegate, Sendable {
    private let session: URLSession
    /// The hosts whose certificates are not checked, in the form that ``comparable(_:)`` gives.
    private let uncheckedHosts: Set<String>
    private let state = Mutex(State())

    private struct State {
        /// Set when the connection is closed. Nothing that arrives after that is counted.
        var isClosed = false
        /// The body bytes that its requests have sent, as URLSession counts them.
        var bytesSent: Int64 = 0
        /// The body bytes that its requests have received, as URLSession counts them.
        var bytesReceived: Int64 = 0
        /// The body bytes that its upload requests sent and that are known to have arrived: what each request sent,
        /// counted when it ends.
        var bytesUploaded: Int64 = 0
        /// The size of the upload body under way.
        var bodySize = Settings.smallestUploadBody
        /// The time of the load request under way, once its metrics have arrived.
        var loadSeconds: TimeInterval?
        /// What its load requests ask for, while it carries load.
        var load: Load?
        /// Why its load stopped, when a load request failed.
        var failure: TestFailure?
        /// The small requests under way, by the identifier of their task.
        var smallRequests: [Int: SmallRequestState] = [:]
    }

    private struct Load {
        let direction: Direction
        let address: URL
    }

    private struct SmallRequestState {
        /// Whoever waits for the request, once they wait.
        var continuation: CheckedContinuation<SmallRequestEnd, Never>?
        /// How the request ended, when it ended before anyone waited: a task cancelled before it starts ends at once.
        var end: SmallRequestEnd?
        /// Its time in seconds, once its metrics have arrived.
        var seconds: TimeInterval?
    }

    /// How a small request ended.
    private struct SmallRequestEnd {
        var error: URLError?
        var status: Int?
        var seconds: TimeInterval?

        /// Whether the server answered with a 2xx status.
        var isSuccess: Bool {
            status.map { (200..<300).contains($0) } ?? false
        }
    }

    /// A connection with a session of its own.
    ///
    /// - Parameters:
    ///   - uncheckedHosts: The hosts whose certificates are not checked: those of a server that carries the mark.
    ///   - waitsForConnectivity: Whether its requests wait a short while for connectivity, rather than fail at once.
    init(uncheckedHosts: Set<String>, waitsForConnectivity: Bool = false) {
        session = URLSession(configuration: Self.configuration(waitsForConnectivity: waitsForConnectivity))
        self.uncheckedHosts = Set(uncheckedHosts.map(Self.comparable))
        super.init()
    }

    /// The settings of every session. Each one changes a measurement.
    private static func configuration(waitsForConnectivity: Bool) -> URLSessionConfiguration {
        // A new ephemeral configuration for each session: a default one remembers that a server offers HTTP/3,
        // and later sessions move to it.
        let configuration = URLSessionConfiguration.ephemeral
        // Apple's 1-byte file may be cached for a day, and a cached answer never reaches the network.
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        // A small request made on a load session (#24) stays on that session's one connection.
        configuration.httpMaximumConnectionsPerHost = 1
        // The byte counts were measured in this mode, and the default may change.
        configuration.usesClassicLoadingMode = true
        if waitsForConnectivity {
            configuration.waitsForConnectivity = true
            configuration.timeoutIntervalForResource = Settings.connectivityWait
        }
        return configuration
    }

    /// The body bytes that its requests have sent so far, as URLSession counts them.
    var bytesSent: Int64 {
        state.withLock { $0.bytesSent }
    }

    /// The body bytes that its requests have received so far, as URLSession counts them.
    var bytesReceived: Int64 {
        state.withLock { $0.bytesReceived }
    }

    /// The body bytes that its load requests have moved so far in a direction: for download what URLSession has
    /// received, and for upload what the requests that have ended sent, which only then is known to have arrived.
    func bytes(_ direction: Direction) -> Int64 {
        state.withLock { state in
            switch direction {
            case .download: state.bytesReceived
            case .upload: state.bytesUploaded
            }
        }
    }

    /// Why its load stopped, when a load request failed.
    var failure: TestFailure? {
        state.withLock { $0.failure }
    }

    /// Starts carrying load: a request in `direction` to `address`, and each time one ends without an error, the
    /// next one at once. A request that fails stops the load and sets ``failure``.
    func startLoading(_ direction: Direction, at address: URL) {
        let load = Load(direction: direction, address: address)
        let task = state.withLock { state -> URLSessionTask? in
            guard !state.isClosed else { return nil }
            state.load = load
            return makeLoadTask(load, bodySize: state.bodySize)
        }
        task?.resume()
    }

    /// Makes a small request and returns its time: from sending the request to receiving the whole response
    /// (`requestStartDate` to `responseEndDate`, which URLSession gives to the microsecond). It has no time when the
    /// server answers with a status that is not 2xx.
    ///
    /// It throws the ``TestFailure`` when URLSession reports the request as failed, and `CancellationError` when it is
    /// cancelled or the connection is closed.
    func time(_ request: SmallRequest) async throws -> Duration? {
        let end = try await send(request)
        guard end.isSuccess, let seconds = end.seconds else {
            return nil
        }
        return .seconds(seconds)
    }

    /// Makes a small request and returns when the server answers it with a 2xx status.
    ///
    /// It throws the ``TestFailure`` when URLSession reports the request as failed or the answer is not 2xx, and
    /// `CancellationError` when it is cancelled or the connection is closed.
    func check(_ request: SmallRequest) async throws {
        guard try await send(request).isSuccess else {
            throw TestFailure.wrongAnswer
        }
    }

    /// Sends a small request and returns how the server answered it.
    ///
    /// It throws the ``TestFailure`` when URLSession reports the request as failed, and `CancellationError` when it is
    /// cancelled or the connection is closed.
    private func send(_ request: SmallRequest) async throws -> SmallRequestEnd {
        // The request's entry is made with its task, in one locked step, so that its end always finds it: a task
        // cancelled before it starts ends at once, without being resumed, and its end then waits in the entry.
        let task = state.withLock { state -> URLSessionTask? in
            guard !state.isClosed else { return nil }
            let task = makeTask(Self.request(request.headersOnly ? "HEAD" : "GET", to: request.address))
            state.smallRequests[task.taskIdentifier] = SmallRequestState()
            return task
        }
        guard let task else {
            throw CancellationError()
        }
        let end = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let ended = state.withLock { state -> SmallRequestEnd? in
                    if let end = state.smallRequests[task.taskIdentifier]?.end {
                        state.smallRequests[task.taskIdentifier] = nil
                        return end
                    }
                    state.smallRequests[task.taskIdentifier]?.continuation = continuation
                    return nil
                }
                if let ended {
                    continuation.resume(returning: ended)
                } else {
                    task.resume()
                }
            }
        } onCancel: {
            task.cancel()
        }
        if let error = end.error {
            if error.code == .cancelled {
                throw CancellationError()
            }
            throw TestFailure(error)
        }
        return end
    }

    /// Stops the connection: cancels its tasks and invalidates its session. Nothing that arrives after this is
    /// counted, so its byte counts stay as they are at this moment.
    func close() {
        state.withLock { $0.isClosed = true }
        session.invalidateAndCancel()
    }

    /// A task for a request, not yet started, with the connection as its delegate: an upload task when the request
    /// has a body.
    ///
    /// It is made while the state is locked, so that `close()` cannot invalidate the session between the check that
    /// the connection is open and the making of the task.
    private func makeTask(_ request: URLRequest, body: Data? = nil) -> URLSessionTask {
        let task = if let body { session.uploadTask(with: request, from: body) } else { session.dataTask(with: request) }
        task.delegate = self
        return task
    }

    /// The task of a load request: a download, or an upload of a body of `bodySize` bytes.
    private func makeLoadTask(_ load: Load, bodySize: Int) -> URLSessionTask {
        switch load.direction {
        case .download:
            return makeTask(Self.request("GET", to: load.address))
        case .upload:
            var request = Self.request("POST", to: load.address)
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            // A slice of the one shared body, so that URLSession sets its length.
            return makeTask(request, body: Self.uploadBody.prefix(bodySize))
        }
    }

    /// The body that every upload request takes a slice of: zeros, as large as the largest body.
    private static let uploadBody = Data(count: Settings.largestUploadBody)

    /// The size of the next upload body: one that takes a quarter of a second at the rate at which the last body went,
    /// at most twice the last body, and between 16 KiB and 20 MiB.
    ///
    /// Doubling at most, one body that went fast, as through a buffer on the path, cannot start a body too large to end
    /// in time.
    static func nextBodySize(after size: Int, took seconds: TimeInterval) -> Int {
        let atLastRate = Double(size) * Settings.uploadBodyTime / seconds
        let next = min(atLastRate, 2 * Double(size))
        return Int(min(max(next, Double(Settings.smallestUploadBody)), Double(Settings.largestUploadBody)).rounded())
    }

    /// A request to an address, with what every request asks.
    private static func request(_ method: String, to address: URL) -> URLRequest {
        var request = URLRequest(url: address)
        request.httpMethod = method
        // As the draft requires (section 7). URLSession counts received bytes after decoding, so a compressed answer
        // would read as a far higher speed.
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        return request
    }

    /// Why a load request failed, or nil when it ended well.
    private static func failure(of task: URLSessionTask, in direction: Direction, error: URLError?, status: Int?) -> TestFailure? {
        if let error {
            return TestFailure(error)
        }
        // An answer that is not 2xx is a failure. Redirects are not followed, so a redirect is such an answer.
        guard let status, (200..<300).contains(status) else {
            return .wrongAnswer
        }
        // A download request that ends without any body bytes counts as a failed connection.
        if direction == .download && task.countOfBytesReceived == 0 {
            return .wrongAnswer
        }
        return nil
    }

    /// A host in a form that can be compared: in lowercase, and an IPv6 address without its brackets.
    private static func comparable(_ host: String) -> String {
        host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
    }

    // MARK: - The tasks' delegate

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        let space = challenge.protectionSpace
        // With the mark, a certificate goes unchecked only for the hosts of the server's own addresses, and only for
        // the challenge about the server's certificate. Every other host and every other challenge is checked as usual.
        if space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           uncheckedHosts.contains(Self.comparable(space.host)),
           let trust = space.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        // Not followed: the task ends with the redirect as its answer.
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        state.withLock { state in
            if !state.isClosed {
                state.bytesReceived += Int64(data.count)
            }
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        // The same count as `countOfBytesSent`: bytes as URLSession hands them to the system, for the data used.
        state.withLock { state in
            if !state.isClosed {
                state.bytesSent += bytesSent
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        // The metrics arrive before the task ends, also for a cancelled task. They time a small request, and a load
        // request, whose time sizes the next upload body.
        guard let transaction = metrics.transactionMetrics.last,
              let start = transaction.requestStartDate,
              let end = transaction.responseEndDate
        else { return }
        let seconds = end.timeIntervalSince(start)
        state.withLock { state in
            if state.smallRequests[task.taskIdentifier] != nil {
                state.smallRequests[task.taskIdentifier]?.seconds = seconds
            } else {
                state.loadSeconds = seconds
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let error = error.map { $0 as? URLError ?? URLError(.unknown) }
        let status = (task.response as? HTTPURLResponse)?.statusCode
        typealias Waiting = (continuation: CheckedContinuation<SmallRequestEnd, Never>, end: SmallRequestEnd)
        let (waiting, nextTask) = state.withLock { state -> (Waiting?, URLSessionTask?) in
            if var smallRequest = state.smallRequests[task.taskIdentifier] {
                let end = SmallRequestEnd(error: error, status: status, seconds: smallRequest.seconds)
                guard let continuation = smallRequest.continuation else {
                    // Nobody waits for it yet: its end waits in its entry.
                    smallRequest.end = end
                    state.smallRequests[task.taskIdentifier] = smallRequest
                    return (nil, nil)
                }
                state.smallRequests[task.taskIdentifier] = nil
                return ((continuation, end), nil)
            }
            guard !state.isClosed, let load = state.load else {
                return (nil, nil)
            }
            if let failure = Self.failure(of: task, in: load.direction, error: error, status: status) {
                state.failure = failure
                state.load = nil
                return (nil, nil)
            }
            if load.direction == .upload {
                // Now that the server has answered, what the request sent is known to have arrived, and it counts in
                // the second in which the request ends. A request that a server answers before the body starts ends
                // with nothing sent, and counts nothing. A body sent again is counted once.
                state.bytesUploaded += min(task.countOfBytesSent, Int64(state.bodySize))
                if let seconds = state.loadSeconds {
                    state.bodySize = Self.nextBodySize(after: state.bodySize, took: seconds)
                }
            }
            state.loadSeconds = nil
            return (nil, makeLoadTask(load, bodySize: state.bodySize))
        }
        if let waiting {
            waiting.continuation.resume(returning: waiting.end)
        }
        nextTask?.resume()
    }
}

extension TestFailure {
    /// The kind of failure that an error of URLSession is.
    init(_ error: URLError) {
        switch error.code {
        case .appTransportSecurityRequiresSecureConnection:
            self = .plainHTTPRefused
        case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot,
             .serverCertificateNotYetValid, .secureConnectionFailed:
            // The system refuses a certificate that it cannot verify with -1200 at an address that is not local,
            // even with the mark. That error carries no peer trust, so it cannot be told from other failed handshakes,
            // such as https to a port that serves plain HTTP, which are counted the same way.
            self = .certificateNotVerified
        case .badServerResponse, .cannotParseResponse, .cannotDecodeRawData, .cannotDecodeContentData,
             .zeroByteResource, .userAuthenticationRequired, .userCancelledAuthentication,
             .clientCertificateRequired, .clientCertificateRejected, .redirectToNonExistentLocation:
            self = .wrongAnswer
        default:
            self = .unreachable
        }
    }
}
