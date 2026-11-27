import Foundation
import Synchronization
@testable import TsubameEngine

/// A clock whose time moves only when the engine sleeps on it.
///
/// A moving clock jumps to the deadline at once, so a 20-second test runs in no time.
/// A stopped clock never reaches it: a sleep ends only when its task is cancelled.
final class TestClock: Clock, Sendable {
    struct Instant: InstantProtocol {
        var offset: Duration

        func advanced(by duration: Duration) -> Instant {
            Instant(offset: offset + duration)
        }

        func duration(to other: Instant) -> Duration {
            other.offset - offset
        }

        static func < (lhs: Instant, rhs: Instant) -> Bool {
            lhs.offset < rhs.offset
        }
    }

    private let moves: Bool
    private let current = Mutex(Instant(offset: .zero))

    init(moves: Bool = true) {
        self.moves = moves
    }

    var now: Instant {
        current.withLock { $0 }
    }

    var minimumResolution: Duration {
        .zero
    }

    /// Seconds since the clock started.
    var seconds: Double {
        now.offset / .seconds(1)
    }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        guard moves else {
            while true { try await Task.sleep(for: .seconds(60)) }
        }
        try Task.checkCancellation()
        current.withLock { $0 = max($0, deadline) }
    }
}

/// A network for tests.
///
/// Its connections receive bytes as a function of the test clock's time. Their download requests give the
/// scripted responses in turn, and once those are used up, a request lasts until it is cancelled.
final class FakeNetwork: Network {
    enum Response: Sendable {
        case status(Int)
        case failure(any Error)
    }

    let clock: TestClock
    private let bytes: @Sendable (_ seconds: Double) -> Int64
    private let responses: [Response]
    private let opened = Mutex<[FakeConnection]>([])
    private let started = AsyncStream<FakeConnection>.makeStream()

    init(clock: TestClock, responses: [Response] = [], bytes: @escaping @Sendable (_ seconds: Double) -> Int64 = { _ in 0 }) {
        self.clock = clock
        self.responses = responses
        self.bytes = bytes
    }

    /// The connections opened so far.
    var connections: [FakeConnection] {
        opened.withLock { $0 }
    }

    /// Each connection on which a download request starts, once for each request.
    var requestsStarted: AsyncStream<FakeConnection> {
        started.stream
    }

    func makeConnection(skipsCertificateCheck: Bool) -> any Connection {
        let connection = FakeConnection(
            skipsCertificateCheck: skipsCertificateCheck,
            responses: responses,
            bytesReceived: { [clock, bytes] in bytes(clock.seconds) },
            requestStarted: { [started] in started.continuation.yield($0) }
        )
        opened.withLock { $0.append(connection) }
        return connection
    }
}

final class FakeConnection: Connection {
    let skipsCertificateCheck: Bool
    private let received: @Sendable () -> Int64
    private let requestStarted: @Sendable (FakeConnection) -> Void
    private let state: Mutex<State>
    private let closing = AsyncStream<Void>.makeStream()

    private struct State {
        var responses: [FakeNetwork.Response]
        var requests: [URL] = []
        var cancelledRequests = 0
        var isClosed = false
    }

    init(
        skipsCertificateCheck: Bool,
        responses: [FakeNetwork.Response],
        bytesReceived: @escaping @Sendable () -> Int64,
        requestStarted: @escaping @Sendable (FakeConnection) -> Void
    ) {
        self.skipsCertificateCheck = skipsCertificateCheck
        self.received = bytesReceived
        self.requestStarted = requestStarted
        state = Mutex(State(responses: responses))
    }

    /// The addresses of the download requests made so far.
    var requests: [URL] {
        state.withLock { $0.requests }
    }

    /// The download requests that ended because they were cancelled.
    var cancelledRequests: Int {
        state.withLock { $0.cancelledRequests }
    }

    var isClosed: Bool {
        state.withLock { $0.isClosed }
    }

    /// Returns when the connection is closed.
    func waitUntilClosed() async {
        for await _ in closing.stream {}
    }

    var bytesReceived: Int64 {
        received()
    }

    func download(_ address: URL) async throws -> Int {
        let response = state.withLock { state in
            state.requests.append(address)
            return state.responses.isEmpty ? nil : state.responses.removeFirst()
        }
        requestStarted(self)
        switch response {
        case .status(let status):
            return status
        case .failure(let error):
            throw error
        case nil:
            do {
                while true { try await Task.sleep(for: .seconds(60)) }
            } catch {
                state.withLock { $0.cancelledRequests += 1 }
                throw error
            }
        }
    }

    func close() {
        state.withLock { $0.isClosed = true }
        closing.continuation.finish()
    }
}
