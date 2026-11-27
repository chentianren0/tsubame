import Foundation
import Testing
@testable import TsubameEngine

/// The simple measurement, run against the fake network.
@Suite(.timeLimit(.minutes(1)))
struct SpeedTestTests {
    let libreSpeed = Server.Kind.libreSpeed(address: URL(string: "http://127.0.0.1:8989")!)
    let downloadAddress = URL(string: "http://127.0.0.1:8989/backend/garbage.php?ckSize=1024")!

    @Test("A reading each second for 20 seconds, then the result", arguments: [false, true])
    func readingsThenResult(skipsCertificateCheck: Bool) async throws {
        let clock = TestClock()
        // The bytes received grow with the square of the time, so that each second brings more than the last:
        // 1 MB in the first second, 3 MB in the second, and (2k - 1) MB in second k.
        let network = FakeNetwork(clock: clock) { seconds in Int64(seconds * seconds * 1_000_000) }
        let server = Server(libreSpeed, skipsCertificateCheck: skipsCertificateCheck)

        var readings: [Reading] = []
        var results: [TestResult] = []
        for try await event in SpeedTest(server: server, network: network, clock: clock).run() {
            switch event {
            case .reading(let metric, let reading):
                #expect(metric == .downloadSpeed)
                #expect(results.isEmpty)
                readings.append(reading)
            case .finished(let result):
                results.append(result)
            }
        }

        let seconds: [Double] = (1...20).map { Double($0) }
        let megabitsPerSecond: [Double] = seconds.map { (2 * $0 - 1) * 8 }
        #expect(readings.map(\.time) == seconds)
        #expect(readings.map(\.value) == megabitsPerSecond)
        let result = try #require(results.first)
        #expect(results.count == 1)
        #expect(result.server == server)
        #expect(result.duration == 20)
        #expect(result.bytesReceived == 400_000_000)
        #expect(result.bytesSent == 0)
        // 400 MB in 20 seconds.
        #expect(result.metrics == [.downloadSpeed: MetricResult(value: 160, confidence: nil, readings: readings)])

        let connection = try #require(network.connections.first)
        #expect(network.connections.count == 1)
        #expect(connection.skipsCertificateCheck == skipsCertificateCheck)
        #expect(connection.isClosed)
    }

    @Test("When a request ends, the next one starts at once on the same connection")
    func restartsWhenARequestEnds() async throws {
        let network = FakeNetwork(
            clock: TestClock(moves: false),
            responses: [.status(200), .status(206), .status(503)]
        )
        let events = SpeedTest(server: Server(libreSpeed), network: network, clock: network.clock).run()
        await #expect(throws: TestError.httpStatus(503)) {
            for try await _ in events {}
        }
        let connection = try #require(network.connections.first)
        #expect(network.connections.count == 1)
        #expect(connection.requests == [downloadAddress, downloadAddress, downloadAddress])
        #expect(connection.isClosed)
    }

    @Test("An HTTP error status fails the test")
    func errorStatusFails() async throws {
        let network = FakeNetwork(clock: TestClock(moves: false), responses: [.status(404)])
        let events = SpeedTest(server: Server(libreSpeed), network: network, clock: network.clock).run()
        await #expect(throws: TestError.httpStatus(404)) {
            for try await _ in events {}
        }
        #expect(network.connections.first?.isClosed == true)
    }

    @Test("A request that fails fails the test with its error")
    func failedRequestFails() async throws {
        let network = FakeNetwork(
            clock: TestClock(moves: false),
            responses: [.failure(URLError(.serverCertificateUntrusted))]
        )
        let events = SpeedTest(server: Server(libreSpeed), network: network, clock: network.clock).run()
        let error = await #expect(throws: URLError.self) {
            for try await _ in events {}
        }
        #expect(error?.code == .serverCertificateUntrusted)
        #expect(network.connections.first?.isClosed == true)
    }

    @Test("Cancelling the task that reads the stream stops the test")
    func cancellingStops() async throws {
        let network = FakeNetwork(clock: TestClock(moves: false))
        let events = SpeedTest(server: Server(libreSpeed), network: network, clock: network.clock).run()
        let reader = Task {
            var finished = false
            for try await event in events {
                if case .finished = event { finished = true }
            }
            return finished
        }

        var started = network.requestsStarted.makeAsyncIterator()
        let connection = try #require(await started.next())
        reader.cancel()
        await connection.waitUntilClosed()

        #expect(connection.cancelledRequests == 1)
        #expect(try await reader.value == false)
    }

    @Test("A server in Apple's format is refused until its test is built", arguments: [
        Server.Kind.apple,
        .appleFormat(settings: URL(string: "https://127.0.0.1:4043/.well-known/nq")!),
    ])
    func appleFormatIsRefused(kind: Server.Kind) async throws {
        let network = FakeNetwork(clock: TestClock())
        let events = SpeedTest(server: Server(kind), network: network, clock: network.clock).run()
        await #expect(throws: TestError.unsupportedServer) {
            for try await _ in events {}
        }
        #expect(network.connections.isEmpty)
    }
}
