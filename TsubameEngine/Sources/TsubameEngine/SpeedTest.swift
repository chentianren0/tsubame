import Foundation

/// A test against a server, as the app runs it.
public enum SpeedTest {
    /// The time from one speed reading of a direction to the next, in seconds: the length of a step. A direction's
    /// first reading comes one step after the direction began.
    public static let step: TimeInterval = Settings.step / .seconds(1)

    /// Starts a test against a server, with the procedure that the server's kind takes (spec 3.2).
    ///
    /// The stream gives the test's readings as they are taken, and its result last. A test that fails ends the stream
    /// with a ``TestFailure``. A test is stopped by ending the iteration, by leaving the loop or cancelling the task that
    /// reads: the test then cancels its requests and invalidates its sessions, and gives no result.
    public static func run(_ server: Server) -> AsyncThrowingStream<TestUpdate, any Error> {
        AsyncThrowingStream { continuation in
            let test = Task {
                do {
                    let run = TestRun(server: server) { continuation.yield($0) }
                    let result = try await procedure(of: run)
                    continuation.yield(.finished(result))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in test.cancel() }
        }
    }

    /// Apple's servers and a server in Apple's format get the Responsiveness test, which gives way to the classic test
    /// on the same addresses when the server does not offer HTTP/2. The other kinds get the classic test.
    private static func procedure(of run: TestRun) async throws -> TestResult {
        switch run.server.kind {
        case .apple: try await run.responsivenessTest(settings: ResponsivenessAddresses.apple)
        case .appleFormat(let settings): try await run.responsivenessTest(settings: settings)
        case .libreSpeed(let address): try await run.classicTest(.libreSpeed(address))
        case .openSpeedTest(let address): try await run.classicTest(.openSpeedTest(address))
        case .anyAddress(let download, let upload): try await run.classicTest(.anyAddress(download: download, upload: upload))
        }
    }
}

/// What a running test reports.
public enum TestUpdate: Sendable {
    /// A reading of a metric, as it is taken: the average speed each step, each ping before and during the load, each
    /// timing request, and each result of a responsiveness.
    case reading(Metric, Reading)
    /// The test's result. It is the last update.
    case finished(TestResult)
}

/// The kind of failure that ended a test. The app words it: the engine holds no text for the user.
///
/// Its `Codable` form is the name of its case, in which the app keeps a failed test and exports it, as it does with
/// ``TestResult``. Once the app has shipped, a new case is safe, but a case renamed or removed breaks the failed tests
/// already kept on the devices, which no longer decode, and the files already exported.
public enum TestFailure: String, Error, Sendable, Hashable, Codable {
    /// The server could not be reached, or a direction ended with nothing counted in its last steps.
    case unreachable
    /// The system refused plain HTTP for the server's address.
    case plainHTTPRefused
    /// The server's certificate could not be verified.
    case certificateNotVerified
    /// The server answered wrongly: with a status other than 2xx, a redirect among them, with a download that has no
    /// body bytes, or with a settings file that the Responsiveness test refuses.
    case wrongAnswer
}
