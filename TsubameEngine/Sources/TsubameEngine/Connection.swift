import Foundation
import Synchronization

/// A request that the test makes.
///
/// Only the download's answer may be large. A GET or a HEAD expects a small answer, which is kept: one longer than
/// the limit fails as a wrong answer, so that a large or endless file given in its place fills neither the memory nor
/// a data plan. URLSession's timeout counts only time without data, and would never end it.
enum Request: Sendable {
    /// A GET of a small answer: a ping, a timing request's 1-byte file, a server's settings file.
    case get(URL)
    /// A request for the headers only: the ping of OpenSpeedTest and of any address.
    case head(URL)
    /// A GET that carries the download: its body bytes are counted as they arrive, whatever their number, and not
    /// kept.
    case download(URL, counting: Shared<Int64>)
    /// A POST that carries a body: the upload. Its answer is not looked at.
    case post(URL, body: Data)
}

/// What a request that ended well gives back.
struct Answer: Sendable {
    /// From sending the request to receiving the whole answer, in seconds, when URLSession gives it.
    var time: TimeInterval?
    /// The body bytes the request sent, as URLSession counts them.
    var bytesSent: Int64
    /// The body bytes the request received, as URLSession counts them.
    var bytesReceived: Int64
    /// The answer's body, for a GET or a HEAD; empty for the others.
    var body = Data()
    /// The handshakes of the connection that the request set up, when it set one up.
    var handshakes: Handshakes?
    /// The protocol of the request, as URLSession names it: `h2` for HTTP/2, `http/1.1` for HTTP/1.1.
    var protocolName: String?
    /// Whether the request went on a connection that was already open. Over HTTP/2 a request on a session that carries
    /// another one shares its connection.
    var isReusedConnection = false
}

/// The handshakes of a new connection, in seconds.
///
/// URLSession gives their moments in whole milliseconds, so on a local network they read 0 or 1 ms. Through a system
/// proxy, the TCP handshake is the one to the proxy.
struct Handshakes: Sendable {
    /// From the start of the TCP handshake to the start of the TLS handshake.
    var tcp: TimeInterval
    /// The TLS handshake divided by its number of round trips: 1 for TLS 1.3, 2 for TLS 1.2 (draft 5.3). URLSession
    /// never resumes a TLS session, so every handshake is a full one.
    var tlsPerRoundTrip: TimeInterval
}

/// The body bytes that all requests of a test sent and received, as URLSession counts them.
struct Traffic: Sendable {
    var sent: Int64 = 0
    var received: Int64 = 0
}

/// A value that the tasks of a test share, behind a lock.
final class Shared<Value: Sendable>: Sendable {
    private let mutex: Mutex<Value>

    init(_ value: Value) {
        mutex = Mutex(value)
    }

    var value: Value {
        mutex.withLock { $0 }
    }

    func modify(_ change: (inout Value) -> Void) {
        mutex.withLock { change(&$0) }
    }
}

/// Everything the engine does with URLSession: a session with the test's settings, on which requests run.
///
/// A connection runs every request in one way: to its end. A request that ends well gives back its `Answer`. One that
/// fails throws a `TestFailure`: URLSession reported an error for it, or its answer's status is not 2xx. Redirects are
/// not followed, so a redirect is such an answer. One that is cancelled throws `CancellationError`, whatever the moment
/// of the cancel. A connection that carries load makes one such request after another.
///
/// Each connection is a session of its own, because over HTTP/2 one session puts all its requests on one connection.
final class Connection: Sendable {
    private let session: URLSession
    private let isClosed = Mutex(false)
    private let trustsAnyCertificate: Bool
    private let traffic: Shared<Traffic>

    /// - Parameters:
    ///   - trustsAnyCertificate: The mark that the server's certificate is not checked. The session then accepts the
    ///     server's certificate unchecked, for the challenge about the server's certificate only. No list of hosts is
    ///     needed: redirects are not followed, so a session reaches only the server's own addresses.
    ///   - traffic: Where each request adds the body bytes it sent and received, when it ends.
    init(trustsAnyCertificate: Bool, traffic: Shared<Traffic>) {
        // A new ephemeral configuration: a `.default` one remembers that a server offers HTTP/3, and later sessions
        // move to it.
        let configuration = URLSessionConfiguration.ephemeral
        // A cached answer never reaches the network.
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        // The runs were made in this mode, and Apple's header says the default may change.
        configuration.usesClassicLoadingMode = true
        // A server that does not answer fails after 15 seconds, where URLSession's own limit is 60.
        configuration.timeoutIntervalForRequest = 15
        // The session has no delegate of its own: each request's `Exchange` is its task's delegate, and receives the
        // challenge about the server's certificate too.
        session = URLSession(configuration: configuration)
        self.trustsAnyCertificate = trustsAnyCertificate
        self.traffic = traffic
    }

    /// Ends the connection: cancels what still runs on it and invalidates its session.
    ///
    /// A request made on it afterwards ends as cancelled, without a task: a task made in an invalidated session stops
    /// the process. A timing request may pick a connection that carries the load just as its direction ends.
    func close() {
        isClosed.withLock { isClosed in
            isClosed = true
            session.invalidateAndCancel()
        }
    }

    /// Runs a request to its end.
    func run(_ request: Request) async throws -> Answer {
        let exchange = Exchange(for: request, trustsAnyCertificate: trustsAnyCertificate, traffic: traffic)
        let urlRequest = Self.urlRequest(request)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                exchange.start(continuation) {
                    isClosed.withLock { isClosed in
                        guard !isClosed else { return nil }
                        let task = switch request {
                        case .get, .head, .download: session.dataTask(with: urlRequest)
                        case .post(_, let body): session.uploadTask(with: urlRequest, from: body)
                        }
                        task.delegate = exchange
                        return task
                    }
                }
            }
        } onCancel: {
            exchange.cancel()
        }
    }

    private static func urlRequest(_ request: Request) -> URLRequest {
        var urlRequest: URLRequest
        switch request {
        case .get(let url), .download(let url, _):
            urlRequest = URLRequest(url: url)
        case .head(let url):
            urlRequest = URLRequest(url: url)
            urlRequest.httpMethod = "HEAD"
        case .post(let url, _):
            urlRequest = URLRequest(url: url)
            urlRequest.httpMethod = "POST"
            // As the draft asks (section 7).
            urlRequest.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        }
        // As the draft requires (section 7). Without it URLSession asks for gzip, and a compressed answer would not be
        // counted as the bytes of the file.
        urlRequest.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        return urlRequest
    }
}

/// One request on its way: the delegate of its task, which hands the task's end to the caller who waits for it.
///
/// URLSession ends every task it has resumed with `didCompleteWithError`, a cancelled one too, so the caller is woken
/// exactly once. A cancel that comes before the task exists ends the request without making it, and so does a closed
/// connection.
private final class Exchange: NSObject, URLSessionDataDelegate, Sendable {
    private let body: Body
    private let trustsAnyCertificate: Bool
    private let traffic: Shared<Traffic>
    private let state = Mutex(State())

    /// What becomes of the answer's body.
    private enum Body {
        /// Counted as it arrives: the download.
        case counted(Shared<Int64>)
        /// Kept up to the limit: the answer of a GET or a HEAD.
        case small
        /// Not looked at: the upload's answer.
        case ignored
    }

    private struct State {
        var task: URLSessionTask?
        var continuation: CheckedContinuation<Answer, any Error>?
        var isCancelled = false
        var body = Data()
        var isTooLong = false
        var metrics: URLSessionTaskTransactionMetrics?
    }

    init(for request: Request, trustsAnyCertificate: Bool, traffic: Shared<Traffic>) {
        body = switch request {
        case .get, .head: .small
        case .download(_, let counting): .counted(counting)
        case .post: .ignored
        }
        self.trustsAnyCertificate = trustsAnyCertificate
        self.traffic = traffic
    }

    /// Makes the task and resumes it, unless the request was cancelled first or the connection gives no task.
    func start(_ continuation: CheckedContinuation<Answer, any Error>, makeTask: () -> URLSessionTask?) {
        let started = state.withLock { state in
            guard !state.isCancelled, let task = makeTask() else { return false }
            state.task = task
            state.continuation = continuation
            task.resume()
            return true
        }
        if !started {
            continuation.resume(throwing: CancellationError())
        }
    }

    func cancel() {
        let task = state.withLock { state in
            state.isCancelled = true
            return state.task
        }
        task?.cancel()
    }

    /// A small answer that grows past the limit ends its request at once, as a wrong answer.
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        switch body {
        case .counted(let received):
            received.modify { $0 += Int64(data.count) }
        case .small:
            let tooLong = state.withLock { state -> URLSessionTask? in
                guard !state.isTooLong else { return nil }
                state.body.append(data)
                guard state.body.count > Settings.largestSmallAnswer else { return nil }
                state.isTooLong = true
                state.body = Data()
                return state.task
            }
            tooLong?.cancel()
        case .ignored:
            break
        }
    }

    /// The metrics of the request's last transaction. They arrive when the task ends, also for a cancelled task.
    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        state.withLock { $0.metrics = metrics.transactionMetrics.last }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        traffic.modify {
            $0.sent += task.countOfBytesSent
            $0.received += task.countOfBytesReceived
        }
        // Letting go of the task breaks the cycle between the task and its delegate.
        let (continuation, kept, isTooLong, metrics, isCancelled) = state.withLock { state in
            defer {
                state.continuation = nil
                state.task = nil
            }
            return (state.continuation, state.body, state.isTooLong, state.metrics, state.isCancelled)
        }
        continuation?.resume(with: Result {
            if isTooLong {
                throw TestFailure.wrongAnswer
            }
            if let error {
                if isCancelled || (error as? URLError)?.code == .cancelled {
                    throw CancellationError()
                }
                throw TestFailure(error)
            }
            guard let response = task.response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
                throw TestFailure.wrongAnswer
            }
            return Answer(
                time: metrics.flatMap(Self.time),
                bytesSent: task.countOfBytesSent,
                bytesReceived: task.countOfBytesReceived,
                body: kept,
                handshakes: metrics.flatMap(Self.handshakes),
                protocolName: metrics?.networkProtocolName,
                isReusedConnection: metrics?.isReusedConnection ?? false
            )
        })
    }

    /// The time of a request runs from `requestStartDate` to `responseEndDate`, which URLSession gives to the
    /// microsecond.
    private static func time(_ metrics: URLSessionTaskTransactionMetrics) -> TimeInterval? {
        guard let start = metrics.requestStartDate, let end = metrics.responseEndDate else { return nil }
        return end.timeIntervalSince(start)
    }

    /// The handshakes of a request that set up its connection: TCP from `connectStartDate` to
    /// `secureConnectionStartDate`, and TLS from there to `secureConnectionEndDate`.
    private static func handshakes(_ metrics: URLSessionTaskTransactionMetrics) -> Handshakes? {
        guard !metrics.isReusedConnection,
              let connectStart = metrics.connectStartDate,
              let tlsStart = metrics.secureConnectionStartDate,
              let tlsEnd = metrics.secureConnectionEndDate
        else { return nil }
        let roundTrips: Double = metrics.negotiatedTLSProtocolVersion == .TLSv13 ? 1 : 2
        return Handshakes(
            tcp: tlsStart.timeIntervalSince(connectStart),
            tlsPerRoundTrip: tlsEnd.timeIntervalSince(tlsStart) / roundTrips
        )
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if trustsAnyCertificate,
           challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

extension TestFailure {
    /// The kind of failure for an error that URLSession reported.
    init(_ error: any Error) {
        let urlError = error as? URLError
        switch urlError?.code {
        case .appTransportSecurityRequiresSecureConnection:
            self = .plainHTTPRefused
        case .serverCertificateUntrusted, .serverCertificateHasUnknownRoot, .serverCertificateHasBadDate,
             .serverCertificateNotYetValid:
            self = .certificateNotVerified
        // At an address that is not local, the system refuses a certificate it cannot verify before the app is asked:
        // a failed secure connection that carries the server's trust. One to a port without TLS carries none. Measured
        // on iOS and macOS 27.3.
        case .secureConnectionFailed where urlError?.failureURLPeerTrust != nil:
            self = .certificateNotVerified
        case .badServerResponse, .cannotParseResponse, .zeroByteResource, .cannotDecodeRawData,
             .cannotDecodeContentData, .dataLengthExceedsMaximum:
            self = .wrongAnswer
        default:
            self = .unreachable
        }
    }
}
