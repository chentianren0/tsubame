import Foundation

/// A test against a server, as the app runs it.
public enum SpeedTest {
    /// Starts a test against a server, with the procedure that the server's kind takes (spec 3.2).
    ///
    /// The stream gives the test's readings as they are taken, and its result last. A test that fails ends the stream
    /// with a ``TestFailure``. A test is stopped by ending the iteration, by leaving the loop or cancelling the task that
    /// reads: the test then cancels its requests and invalidates its sessions, and gives no result.
    public static func run(_ server: Server) -> AsyncThrowingStream<TestUpdate, any Error> {
        AsyncThrowingStream { continuation in
            let test = Task {
                do {
                    let result = try await procedure(for: server) { continuation.yield($0) }.run()
                    continuation.yield(.finished(result))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in test.cancel() }
        }
    }

    private static func procedure(
        for server: Server,
        report: @escaping @Sendable (TestUpdate) -> Void
    ) -> ClassicTest {
        let addresses: ClassicAddresses = switch server.kind {
        case .libreSpeed(let address): .libreSpeed(address)
        case .openSpeedTest(let address): .openSpeedTest(address)
        case .anyAddress(let download, let upload): .anyAddress(download: download, upload: upload)
        case .apple, .appleFormat: preconditionFailure("The Responsiveness test is built in issue 24.")
        }
        return ClassicTest(server: server, addresses: addresses, report: report)
    }
}

/// What a running test reports.
public enum TestUpdate: Sendable {
    /// A reading of a metric, as it is taken: the average speed each step, and each ping before and during the load.
    case reading(Metric, Reading)
    /// The test's result. It is the last update.
    case finished(TestResult)
}

/// The kind of failure that ended a test. The app words it: the engine holds no text for the user.
public enum TestFailure: Error, Sendable, Hashable {
    /// The server could not be reached, or a direction ended with nothing counted in its last steps.
    case unreachable
    /// The system refused plain HTTP for the server's address.
    case plainHTTPRefused
    /// The server's certificate could not be verified.
    case certificateNotVerified
    /// The server answered wrongly: with a status other than 2xx, a redirect among them, or with a download that has no
    /// body bytes.
    case wrongAnswer
}
