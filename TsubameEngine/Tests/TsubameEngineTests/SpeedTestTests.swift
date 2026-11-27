import Foundation
import Testing
@testable import TsubameEngine

/// The simple measurement, run against the fake network.
@Suite(.timeLimit(.minutes(1)))
struct SpeedTestTests {
    let libreSpeed = Server.Kind.libreSpeed(address: URL(string: "http://127.0.0.1:8989")!)
    let downloadAddress = URL(string: "http://127.0.0.1:8989/backend/garbage.php?ckSize=1024")!

    /// Runs the test to its end, and returns its readings and its results.
    func run(_ server: Server, on network: FakeNetwork) async throws -> (readings: [Reading], results: [TestResult]) {
        var readings: [Reading] = []
        var results: [TestResult] = []
        for try await event in SpeedTest(server: server, network: network, clock: network.clock).run() {
            switch event {
            case .reading(let metric, let reading):
                #expect(metric == .downloadSpeed)
                #expect(results.isEmpty)
                readings.append(reading)
            case .finished(let result):
                results.append(result)
            }
        }
        return (readings, results)
    }

    @Test("A reading each second for 20 seconds, then the result", arguments: [false, true])
    func readingsThenResult(skipsCertificateCheck: Bool) async throws {
        // The bytes received grow with the square of the time, so that each second brings more than the last:
        // 1 MB in the first second, 3 MB in the second, and (2k - 1) MB in second k.
        let network = FakeNetwork { seconds in Int64(seconds * seconds * 1_000_000) }
        let server = Server(libreSpeed, skipsCertificateCheck: skipsCertificateCheck)

        let (readings, results) = try await run(server, on: network)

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
        #expect(connection.requests == [downloadAddress])
        #expect(connection.uncheckedHosts == (skipsCertificateCheck ? ["127.0.0.1"] : []))
        #expect(connection.cancelledRequests == 1)
        #expect(connection.isClosed)
    }

    @Test("Data that arrives after the stop counts as data used, but not in the readings or the speed")
    func dataAfterTheStop() async throws {
        // 1 MB each second, and 5 MB more once the request is cancelled.
        let network = FakeNetwork(lateBytes: 5_000_000) { seconds in Int64(seconds * 1_000_000) }

        let (readings, results) = try await run(Server(libreSpeed), on: network)

        #expect(readings.count == 20)
        #expect(readings.allSatisfy { $0.value == 8 })
        let result = try #require(results.first)
        #expect(result.bytesReceived == 25_000_000)
        #expect(result.metrics[.downloadSpeed]?.value == 8)
    }

    @Test("When a request ends, the next one starts at once on the same connection")
    func restartsWhenARequestEnds() async throws {
        let network = FakeNetwork(clockMoves: false, responses: [.status(200), .status(206), .status(503)])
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
        let network = FakeNetwork(clockMoves: false, responses: [.status(404)])
        let events = SpeedTest(server: Server(libreSpeed), network: network, clock: network.clock).run()
        await #expect(throws: TestError.httpStatus(404)) {
            for try await _ in events {}
        }
        #expect(network.connections.first?.isClosed == true)
    }

    @Test("A request that fails fails the test with its error")
    func failedRequestFails() async throws {
        let network = FakeNetwork(clockMoves: false, responses: [.failure(URLError(.serverCertificateUntrusted))])
        let events = SpeedTest(server: Server(libreSpeed), network: network, clock: network.clock).run()
        let error = await #expect(throws: URLError.self) {
            for try await _ in events {}
        }
        #expect(error?.code == .serverCertificateUntrusted)
        #expect(network.connections.first?.isClosed == true)
    }

    @Test("Cancelling the task that reads the stream stops the test")
    func cancellingStops() async throws {
        let network = FakeNetwork(clockMoves: false)
        let events = SpeedTest(server: Server(libreSpeed), network: network, clock: network.clock).run()
        let reader = Task {
            var finished = false
            for try await event in events {
                if case .finished = event { finished = true }
            }
            return finished
        }

        await network.firstRequest.wait()
        let connection = try #require(network.connections.first)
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
        let network = FakeNetwork()
        let events = SpeedTest(server: Server(kind), network: network, clock: network.clock).run()
        await #expect(throws: TestError.unsupportedServer) {
            for try await _ in events {}
        }
        #expect(network.connections.isEmpty)
    }
}
