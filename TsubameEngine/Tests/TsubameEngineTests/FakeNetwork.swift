import Foundation
import Synchronization
@testable import TsubameEngine

/// A gate that opens once and then stays open.
final class Latch: Sendable {
    private struct State {
        var isOpen = false
        var waiting: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    func open() {
        let waiting = state.withLock { state in
            state.isOpen = true
            defer { state.waiting = [] }
            return state.waiting
        }
        for continuation in waiting { continuation.resume() }
    }

    /// Returns once the gate is open.
    func wait() async {
        await withCheckedContinuation { continuation in
            let isOpen = state.withLock { state in
                if !state.isOpen { state.waiting.append(continuation) }
                return state.isOpen
            }
            if isOpen { continuation.resume() }
        }
    }
}

/// A clock whose time moves only when the engine sleeps on it.
///
/// A moving clock jumps to the deadline at once, so a 20-second test runs in no time. If it is given a gate,
/// it first waits for the gate to open. A stopped clock never reaches the deadline: a sleep ends only when its task
/// is cancelled.
///
/// It supports one task that sleeps on it, as the simple measurement has. Two tasks sleeping on it would each
/// move the time for the other, so the tests of the classic and Responsiveness tests need a clock of their own.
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
    private let start: Latch?
    private let current = Mutex(Instant(offset: .zero))

    init(moves: Bool = true, after start: Latch? = nil) {
        self.moves = moves
        self.start = start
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
        await start?.wait()
        try Task.checkCancellation()
        current.withLock { $0 = max($0, deadline) }
    }
}

/// A network for tests.
///
/// Its connections receive bytes as a function of the test clock's time. Their download requests give the scripted
/// responses in turn. Once those are used up, a request lasts until it is cancelled, and then `lateBytes` more
/// arrive, as data already queued does after a cancel. Its moving clock starts once the first request has started.
///
/// It is made for one connection at a time, as the simple measurement opens: every connection follows the same
/// script and receives the same bytes. The classic and Responsiveness tests, with many connections, need more.
final class FakeNetwork: Network {
    enum Response: Sendable {
        case status(Int)
        case failure(any Error)
    }

    let clock: TestClock
    /// Opens when the first download request starts.
    let firstRequest: Latch
    private let bytes: @Sendable (_ seconds: Double) -> Int64
    private let responses: [Response]
    private let lateBytes: Int64
    private let opened = Mutex<[FakeConnection]>([])

    init(
        clockMoves: Bool = true,
        responses: [Response] = [],
        lateBytes: Int64 = 0,
        bytes: @escaping @Sendable (_ seconds: Double) -> Int64 = { _ in 0 }
    ) {
        let firstRequest = Latch()
        self.firstRequest = firstRequest
        clock = TestClock(moves: clockMoves, after: firstRequest)
        self.responses = responses
        self.lateBytes = lateBytes
        self.bytes = bytes
    }

    /// The connections opened so far.
    var connections: [FakeConnection] {
        opened.withLock { $0 }
    }

    func makeConnection(uncheckedHosts: Set<String>) -> any Connection {
        let connection = FakeConnection(
            uncheckedHosts: uncheckedHosts,
            responses: responses,
            lateBytes: lateBytes,
            bytesReceived: { [clock, bytes] in bytes(clock.seconds) },
            requestStarted: { [firstRequest] in firstRequest.open() }
        )
        opened.withLock { $0.append(connection) }
        return connection
    }
}

final class FakeConnection: Connection {
    let uncheckedHosts: Set<String>
    private let lateBytes: Int64
    private let received: @Sendable () -> Int64
    private let requestStarted: @Sendable () -> Void
    private let state: Mutex<State>
    private let closing = AsyncStream<Void>.makeStream()

    private struct State {
        var responses: [FakeNetwork.Response]
        var requests: [URL] = []
        var cancelledRequests = 0
        var bytesAfterCancel: Int64 = 0
        var isClosed = false
    }

    init(
        uncheckedHosts: Set<String>,
        responses: [FakeNetwork.Response],
        lateBytes: Int64,
        bytesReceived: @escaping @Sendable () -> Int64,
        requestStarted: @escaping @Sendable () -> Void
    ) {
        self.uncheckedHosts = uncheckedHosts
        self.lateBytes = lateBytes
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
        received() + state.withLock { $0.bytesAfterCancel }
    }

    func download(_ address: URL) async throws -> Int {
        let response = state.withLock { state in
            state.requests.append(address)
            return state.responses.isEmpty ? nil : state.responses.removeFirst()
        }
        requestStarted()
        switch response {
        case .status(let status):
            return status
        case .failure(let error):
            throw error
        case nil:
            do {
                while true { try await Task.sleep(for: .seconds(60)) }
            } catch {
                state.withLock { state in
                    state.cancelledRequests += 1
                    state.bytesAfterCancel += lateBytes
                }
                throw error
            }
        }
    }

    func close() {
        state.withLock { $0.isClosed = true }
        closing.continuation.finish()
    }
}
