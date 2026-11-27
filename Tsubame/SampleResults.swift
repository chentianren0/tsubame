#if DEBUG
import Foundation
import SwiftData
import TsubameEngine

/// Results for judging History and the result page without running a test
/// (spec 4). Debug builds only.
///
/// Together they hold both tests, every number of each, a number with no
/// value, each level of confidence, each kind of server, a server whose
/// certificate is not checked, and each kind of connection. Their readings
/// follow the timing of issues 4 and 5, and each number agrees with its
/// readings.
enum SampleResults {
    /// Adds the sample results to History.
    static func insert(into context: ModelContext) throws {
        for sample in all() {
            context.insert(StoredResult(sample.result, connection: sample.connection))
        }
        try context.save()
    }

    /// The sample results, newest first, the newest an hour ago.
    static func all() -> [(result: TestResult, connection: ConnectionKind)] {
        let now = Date.now
        let hour: TimeInterval = 3600
        return [
            (responsiveness(
                server: .apple,
                date: now - hour,
                idle: Delays(tcp: 9.2, tls: 10.1, newRequest: 21.4, loadRequest: 0),
                download: Load(speed: 412.6, seconds: 8, stableAt: 5),
                downloadDelays: Delays(tcp: 24.0, tls: 22.5, newRequest: 41.0, loadRequest: 63.0),
                downloadSettles: true,
                // The upload speed never settles, so its responsiveness is
                // computed once, at the end, with low confidence.
                upload: Load(speed: 38.4, seconds: 20, stableAt: nil),
                uploadDelays: Delays(tcp: 85.0, tls: 80.0, newRequest: 140.0, loadRequest: 260.0),
                uploadSettles: false
            ), .wifi),
            (responsiveness(
                server: Server(.appleFormat(settings: URL(string: "https://192.168.1.20:4043/.well-known/nq")!), skipsCertificateCheck: true),
                date: now - 26 * hour,
                idle: Delays(tcp: 0.6, tls: 0.7, newRequest: 1.4, loadRequest: 0),
                download: Load(speed: 941.2, seconds: 7, stableAt: 4),
                downloadDelays: Delays(tcp: 1.2, tls: 1.1, newRequest: 2.5, loadRequest: 4.8),
                downloadSettles: true,
                // The upload's responsiveness never settles, so it runs for
                // the whole 20 seconds, with medium confidence.
                upload: Load(speed: 936.0, seconds: 20, stableAt: 5),
                uploadDelays: Delays(tcp: 1.3, tls: 1.2, newRequest: 2.8, loadRequest: 6.1),
                uploadSettles: false
            ), .wired),
            (classic(
                server: Server(.libreSpeed(address: URL(string: "http://nas.local/")!)),
                date: now - 50 * hour,
                ping: 3.1,
                download: Load(speed: 623.5, seconds: 8, stableAt: 8),
                downloadLoadedPing: 12.0,
                upload: Load(speed: 512.3, seconds: 9, stableAt: 9),
                uploadLoadedPing: 9.0
            ), .wifi),
            (classic(
                server: Server(.openSpeedTest(address: URL(string: "https://speedtest.example.net/")!)),
                date: now - 5 * 24 * hour,
                ping: 28.6,
                download: Load(speed: 182.4, seconds: 11, stableAt: 11),
                downloadLoadedPing: 95.0,
                upload: Load(speed: 24.7, seconds: 20, stableAt: nil),
                uploadLoadedPing: 140.0
            ), .mobile),
            (classic(
                server: Server(.anyAddress(
                    download: URL(string: "https://downloads.example.com/files/1GB.bin")!,
                    upload: URL(string: "https://uploads.example.com/upload")!
                )),
                date: now - 9 * 24 * hour,
                ping: 41.0,
                download: Load(speed: 8.7, seconds: 20, stableAt: nil),
                downloadLoadedPing: 310.0,
                upload: Load(speed: 2.1, seconds: 20, stableAt: nil),
                // Every small request during the upload failed, so the
                // number was measured but has no value.
                uploadLoadedPing: nil
            ), .mobile),
        ]
    }

    /// How one direction of a test went.
    private struct Load {
        /// The speed the direction reaches, in megabits per second.
        var speed: Double
        /// How long the direction ran, in whole seconds.
        var seconds: Int
        /// The second in which the speed became stable, if it did.
        var stableAt: Int?

        /// How sure the speed is (draft 5.4.1).
        var confidence: Confidence {
            stableAt != nil ? .high : seconds >= 4 ? .medium : .low
        }

        /// The average speed of each second, from `start`.
        func readings(from start: TimeInterval, seed: Double) -> [Reading] {
            (1...seconds).map { second in
                let rampUp = 1 - exp(-Double(second) / 1.2)
                let value = speed * rampUp * (1 + 0.02 * wobble(second, seed: seed))
                return Reading(time: start + Double(second), value: value)
            }
        }

        /// The speed: the average of the second in which it became stable, or the last.
        func speed(of readings: [Reading]) -> MetricResult {
            MetricResult(value: readings[(stableAt ?? seconds) - 1].value, confidence: confidence, readings: readings)
        }

        /// The bytes the direction moved, from its average of each second.
        func bytes(of readings: [Reading]) -> Int64 {
            Int64(readings.reduce(0) { $0 + $1.value } * 125_000)
        }
    }

    /// The typical times of the timing requests, in milliseconds.
    private struct Delays {
        var tcp: Double
        var tls: Double
        var newRequest: Double
        var loadRequest: Double
    }

    // MARK: The classic test

    private static func classic(
        server: Server,
        date: Date,
        ping: Double,
        download: Load,
        downloadLoadedPing: Double?,
        upload: Load,
        uploadLoadedPing: Double?
    ) -> TestResult {
        // Twenty small requests, one after another, one of them slow.
        var time = 0.1
        let pings = (0..<20).map { index in
            let value = ping * (index == 13 ? 2.6 : 1 + 0.15 * wobble(index, seed: ping))
            time += value / 1000
            return Reading(time: time, value: value)
        }
        let jitter = zip(pings, pings.dropFirst()).map { abs($1.value - $0.value) }.reduce(0, +) / 19

        let downloadStart = time + 0.3
        let downloadSpeeds = download.readings(from: downloadStart, seed: 1)
        let uploadStart = downloadStart + Double(download.seconds) + 0.5
        let uploadSpeeds = upload.readings(from: uploadStart, seed: 2)

        return TestResult(
            server: server,
            date: date,
            duration: uploadStart + Double(upload.seconds) + 0.2,
            bytesSent: upload.bytes(of: uploadSpeeds),
            bytesReceived: download.bytes(of: downloadSpeeds),
            metrics: [
                .downloadSpeed: download.speed(of: downloadSpeeds),
                .uploadSpeed: upload.speed(of: uploadSpeeds),
                .ping: MetricResult(value: trimmedMean(pings.map(\.value)), confidence: nil, readings: pings),
                .jitter: MetricResult(value: jitter, confidence: nil, readings: []),
                .downloadBusyPing: loadedPing(downloadLoadedPing, from: downloadStart, seconds: download.seconds),
                .uploadBusyPing: loadedPing(uploadLoadedPing, from: uploadStart, seconds: upload.seconds),
            ]
        )
    }

    /// A ping while a direction loads the connection: a reading every quarter
    /// of a second, and their trimmed mean over the last 4 seconds. Without a
    /// typical value, every request failed: no readings and no value.
    private static func loadedPing(_ typical: Double?, from start: TimeInterval, seconds: Int) -> MetricResult {
        guard let typical else {
            return MetricResult(value: nil, confidence: nil, readings: [])
        }
        let readings = (1...(seconds * 4)).map { index in
            Reading(time: start + Double(index) / 4, value: typical * (1 + 0.2 * wobble(index, seed: typical)))
        }
        let end = start + Double(seconds)
        let lastSeconds = readings.filter { $0.time > end - 4 }.map(\.value)
        return MetricResult(value: trimmedMean(lastSeconds), confidence: nil, readings: readings)
    }

    // MARK: The Responsiveness test

    private static func responsiveness(
        server: Server,
        date: Date,
        idle: Delays,
        download: Load,
        downloadDelays: Delays,
        downloadSettles: Bool,
        upload: Load,
        uploadDelays: Delays,
        uploadSettles: Bool
    ) -> TestResult {
        // Twenty timing requests on new connections, one after another. The
        // system gives handshake times in whole milliseconds.
        var time = 0.1
        var tcp: [Reading] = []
        var tls: [Reading] = []
        var requests: [Reading] = []
        for index in 0..<20 {
            let handshake = (idle.tcp * (1 + 0.1 * wobble(index, seed: 1))).rounded()
            let secure = (idle.tls * (1 + 0.1 * wobble(index, seed: 2))).rounded()
            let request = idle.newRequest * (1 + 0.15 * wobble(index, seed: 3))
            time += (handshake + secure + request) / 1000
            tcp.append(Reading(time: time, value: handshake))
            tls.append(Reading(time: time, value: secure))
            requests.append(Reading(time: time, value: request))
        }
        let idleTimes = [tcp, tls, requests].map { trimmedMean($0.map(\.value)) }
        let idleDelay = idleTimes.allSatisfy { $0 != nil } ? idleTimes.compactMap { $0 }.reduce(0, +) / 3 : nil

        let downloadStart = time + 0.3
        let downloadSpeeds = download.readings(from: downloadStart, seed: 4)
        let uploadStart = downloadStart + Double(download.seconds) + 0.5
        let uploadSpeeds = upload.readings(from: uploadStart, seed: 5)

        var metrics: [Metric: MetricResult] = [
            .downloadSpeed: download.speed(of: downloadSpeeds),
            .uploadSpeed: upload.speed(of: uploadSpeeds),
            .idleDelay: MetricResult(value: idleDelay, confidence: nil, readings: []),
            .idleTCPHandshake: MetricResult(value: idleTimes[0], confidence: nil, readings: tcp),
            .idleTLSHandshake: MetricResult(value: idleTimes[1], confidence: nil, readings: tls),
            .idleRequest: MetricResult(value: idleTimes[2], confidence: nil, readings: requests),
        ]
        metrics.merge(
            loaded(download, delays: downloadDelays, settles: downloadSettles, from: downloadStart, seed: 6,
                   responsiveness: .downloadResponsiveness, tcp: .downloadTCPHandshake, tls: .downloadTLSHandshake,
                   newRequest: .downloadNewConnectionRequest, loadRequest: .downloadLoadConnectionRequest)
        ) { $1 }
        metrics.merge(
            loaded(upload, delays: uploadDelays, settles: uploadSettles, from: uploadStart, seed: 7,
                   responsiveness: .uploadResponsiveness, tcp: .uploadTCPHandshake, tls: .uploadTLSHandshake,
                   newRequest: .uploadNewConnectionRequest, loadRequest: .uploadLoadConnectionRequest)
        ) { $1 }

        return TestResult(
            server: server,
            date: date,
            duration: uploadStart + Double(upload.seconds) + 0.2,
            bytesSent: upload.bytes(of: uploadSpeeds),
            bytesReceived: download.bytes(of: downloadSpeeds),
            metrics: metrics
        )
    }

    /// The responsiveness of one direction and the four times behind it.
    ///
    /// A result is computed each second from the second in which the speed
    /// became stable; if it never did, once, at the end (issue 5). Each time's
    /// readings are its trimmed mean in each of those seconds.
    private static func loaded(
        _ load: Load,
        delays: Delays,
        settles: Bool,
        from start: TimeInterval,
        seed: Double,
        responsiveness: Metric,
        tcp: Metric,
        tls: Metric,
        newRequest: Metric,
        loadRequest: Metric
    ) -> [Metric: MetricResult] {
        let seconds = Array((load.stableAt ?? load.seconds)...load.seconds)
        func times(_ typical: Double, seed offset: Double) -> [Reading] {
            seconds.map { second in
                Reading(time: start + Double(second), value: typical * (1 + 0.03 * wobble(second, seed: seed + offset)))
            }
        }
        let tcpTimes = times(delays.tcp, seed: 0.1)
        let tlsTimes = times(delays.tls, seed: 0.2)
        let newTimes = times(delays.newRequest, seed: 0.3)
        let loadTimes = times(delays.loadRequest, seed: 0.4)
        let results = seconds.indices.map { index in
            let onNewConnections = 60_000 / ((tcpTimes[index].value + tlsTimes[index].value + newTimes[index].value) / 3)
            let onLoadConnections = 60_000 / loadTimes[index].value
            return Reading(time: tcpTimes[index].time, value: (onNewConnections + onLoadConnections) / 2)
        }
        let confidence: Confidence = settles ? .high : seconds.count >= 4 && load.stableAt != nil ? .medium : .low
        return [
            responsiveness: MetricResult(value: results.last?.value, confidence: confidence, readings: results),
            tcp: MetricResult(value: tcpTimes.last?.value, confidence: nil, readings: tcpTimes),
            tls: MetricResult(value: tlsTimes.last?.value, confidence: nil, readings: tlsTimes),
            newRequest: MetricResult(value: newTimes.last?.value, confidence: nil, readings: newTimes),
            loadRequest: MetricResult(value: loadTimes.last?.value, confidence: nil, readings: loadTimes),
        ]
    }

    // MARK: Helpers

    /// A number between -1 and 1 that changes from one index to the next, the
    /// same on every run.
    private static func wobble(_ index: Int, seed: Double) -> Double {
        (sin(Double(index) * 1.7 + seed) + sin(Double(index) * 0.61 + seed * 3)) / 2
    }

    /// The mean after dropping the slowest ⌊n/20⌋ readings (issue 4).
    private static func trimmedMean(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let kept = values.sorted().dropLast(values.count / 20)
        return kept.reduce(0, +) / Double(kept.count)
    }
}
#endif
