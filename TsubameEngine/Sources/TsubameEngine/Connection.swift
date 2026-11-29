import Foundation
import Synchronization

/// A request that the test makes.
enum Request: Sendable {
    /// A GET: the download, and LibreSpeed's ping.
    case get(URL)
    /// A request for the headers only: the ping of OpenSpeedTest and of any address.
    case head(URL)
    /// A POST that carries a body: the upload.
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
    func close() {
        session.invalidateAndCancel()
    }

    /// Runs a request to its end.
    ///
    /// - Parameter received: Where a download adds its body bytes as they arrive.
    func run(_ request: Request, receiving received: Shared<Int64>? = nil) async throws -> Answer {
        let exchange = Exchange(trustsAnyCertificate: trustsAnyCertificate, received: received, traffic: traffic)
        let urlRequest = Self.urlRequest(request)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                exchange.start(continuation) {
                    let task = switch request {
                    case .get, .head: session.dataTask(with: urlRequest)
                    case .post(_, let body): session.uploadTask(with: urlRequest, from: body)
                    }
                    task.delegate = exchange
                    return task
                }
            }
        } onCancel: {
            exchange.cancel()
        }
    }

    private static func urlRequest(_ request: Request) -> URLRequest {
        var urlRequest: URLRequest
        switch request {
        case .get(let url):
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
/// exactly once. A cancel that comes before the task exists ends the request without making it.
private final class Exchange: NSObject, URLSessionDataDelegate, Sendable {
    private let trustsAnyCertificate: Bool
    private let received: Shared<Int64>?
    private let traffic: Shared<Traffic>
    private let state = Mutex(State())

    private struct State {
        var task: URLSessionTask?
        var continuation: CheckedContinuation<Answer, any Error>?
        var isCancelled = false
        var time: TimeInterval?
    }

    init(trustsAnyCertificate: Bool, received: Shared<Int64>?, traffic: Shared<Traffic>) {
        self.trustsAnyCertificate = trustsAnyCertificate
        self.received = received
        self.traffic = traffic
    }

    /// Makes the task and resumes it, unless the request was cancelled first.
    func start(_ continuation: CheckedContinuation<Answer, any Error>, makeTask: () -> URLSessionTask) {
        let started = state.withLock { state in
            guard !state.isCancelled else { return false }
            let task = makeTask()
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

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        received?.modify { $0 += Int64(data.count) }
    }

    /// The time of a request runs from `requestStartDate` to `responseEndDate` of its last transaction, which URLSession
    /// gives to the microsecond. The metrics arrive when the task ends, also for a cancelled task.
    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let last = metrics.transactionMetrics.last,
              let start = last.requestStartDate,
              let end = last.responseEndDate
        else { return }
        state.withLock { $0.time = end.timeIntervalSince(start) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        traffic.modify {
            $0.sent += task.countOfBytesSent
            $0.received += task.countOfBytesReceived
        }
        // Letting go of the task breaks the cycle between the task and its delegate.
        let (continuation, time, isCancelled) = state.withLock { state in
            defer {
                state.continuation = nil
                state.task = nil
            }
            return (state.continuation, state.time, state.isCancelled)
        }
        continuation?.resume(with: Result {
            if let error {
                if isCancelled || (error as? URLError)?.code == .cancelled {
                    throw CancellationError()
                }
                throw TestFailure(error)
            }
            guard let response = task.response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
                throw TestFailure.wrongAnswer
            }
            return Answer(time: time, bytesSent: task.countOfBytesSent, bytesReceived: task.countOfBytesReceived)
        })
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
