import Foundation

/// A test against one server (spec 3.1). The engine chooses the procedure for the kind of server.
///
/// ```swift
/// for try await event in SpeedTest(server: server).run() {
///     switch event {
///     case .reading(let metric, let reading): …
///     case .finished(let result): …
///     }
/// }
/// ```
public struct SpeedTest: Sendable {
    public let server: Server

    public init(server: Server) {
        self.server = server
    }

    /// Starts the test.
    ///
    /// The stream gives the readings while the test runs, then the result, and then it ends. A test that fails ends
    /// the stream with a ``TestFailure``. To stop the test, cancel the task that reads the stream, or stop reading it:
    /// a stopped test gives no result.
    public func run() -> AsyncThrowingStream<TestEvent, any Error> {
        let (stream, continuation) = AsyncThrowingStream<TestEvent, any Error>.makeStream()
        let task = Task {
            do {
                let result = try await measure { continuation.yield(.reading($0, $1)) }
                continuation.yield(.finished(result))
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    private func measure(reporting report: @escaping @Sendable (Metric, Reading) -> Void) async throws -> TestResult {
        guard let addresses = server.classicAddresses else {
            preconditionFailure("The Responsiveness test, for Apple's servers and Apple's format, is issue 24.")
        }
        let test = ClassicTest(server: server, addresses: addresses, uncheckedHosts: server.uncheckedHosts, report: report)
        return try await test.run()
    }
}

/// What a running test reports.
public enum TestEvent: Sendable {
    /// A reading of one metric, as it is taken.
    case reading(Metric, Reading)
    /// The test has ended with this result. It is the last event.
    case finished(TestResult)
}

/// Why a test failed, or the request that checks a server. The app words it: the engine holds no text for the user.
public enum TestFailure: Error, Sendable, Hashable {
    /// The server could not be reached.
    case unreachable
    /// The system refused plain HTTP for the server's address.
    case plainHTTPRefused
    /// The server's certificate could not be verified.
    case certificateNotVerified
    /// The server answered wrongly: with a status that is not 2xx, a redirect among them, with a download that has
    /// no body, or so that a whole direction moved no bytes.
    case wrongAnswer
}

/// One direction of a test. A test measures download first, then upload (spec 3.1).
enum Direction: Sendable {
    case download
    case upload
}

extension Server {
    /// Makes the server's own small request once: the one its ping uses, and for a server in Apple's format a request
    /// for its settings address (#25). It tells whether the server answers and whether its certificate can be
    /// verified: it returns when the answer has a 2xx status, and otherwise throws the ``TestFailure`` that says
    /// which kind of failure it was.
    ///
    /// The system may refuse the first request to a server on the local network at once, while it shows its Local
    /// Network question (TN3179), so this request waits a short while for connectivity.
    public func check() async throws {
        let connection = Connection(uncheckedHosts: uncheckedHosts, waitsForConnectivity: true)
        defer { connection.close() }
        guard try await connection.time(smallRequest) != nil else {
            throw TestFailure.wrongAnswer
        }
    }
}
