// Runs a test against a server with the engine, and prints its readings and its result.
//
// It is how the engine is run for real. It is not under App Transport Security, so it reaches plain HTTP addresses
// that the app would refuse.

import Foundation
import TsubameEngine

let usage = """
    usage: tsubame-cli librespeed <address> [options]
           tsubame-cli openspeedtest <address> [options]
           tsubame-cli any <download address> <upload address> [options]

    options:
      --skip-certificate-check  accept the server's certificate without checking it
      --stop-after <seconds>    stop the test after this many seconds, then wait 3 seconds before exiting
    """

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(2)
}

var positional: [String] = []
var skipsCertificateCheck = false
var stopAfter: Double?
var arguments = CommandLine.arguments.dropFirst()
while let argument = arguments.popFirst() {
    switch argument {
    case "--skip-certificate-check":
        skipsCertificateCheck = true
    case "--stop-after":
        guard let value = arguments.popFirst().flatMap(Double.init) else { fail(usage) }
        stopAfter = value
    default:
        positional.append(argument)
    }
}

func address(_ text: String) -> URL {
    guard let url = URL(string: text), url.host() != nil else { fail("not an address: \(text)") }
    return url
}

let kind: Server.Kind = switch (positional.first, positional.count) {
case ("librespeed", 2): .libreSpeed(address: address(positional[1]))
case ("openspeedtest", 2): .openSpeedTest(address: address(positional[1]))
case ("any", 3): .anyAddress(download: address(positional[1]), upload: address(positional[2]))
default: fail(usage)
}
let server = Server(kind, skipsCertificateCheck: skipsCertificateCheck)

func number(_ value: Double?, _ digits: Int = 2) -> String {
    value.map { String(format: "%.\(digits)f", $0) } ?? "none"
}

func unit(_ metric: Metric) -> String {
    switch metric {
    case .downloadSpeed, .uploadSpeed: "Mbit/s"
    default: "ms"
    }
}

func printResult(_ result: TestResult) {
    print("\nresult")
    for metric in Metric.allCases {
        guard let measured = result.metrics[metric] else { continue }
        var line = "  \(metric.rawValue.padding(toLength: 18, withPad: " ", startingAt: 0))"
            + "\(number(measured.value)) \(unit(metric))"
        if let confidence = measured.confidence {
            line += ", \(confidence.rawValue) confidence, \(measured.readings.count) steps"
        } else if !measured.readings.isEmpty {
            line += ", \(measured.readings.count) readings"
        }
        print(line)
    }
    let megabytes = { (bytes: Int64) in number(Double(bytes) / 1_000_000, 1) }
    print("  data used         sent \(megabytes(result.bytesSent)) MB, received \(megabytes(result.bytesReceived)) MB")
    print("  duration          \(number(result.duration, 1)) s")
}

let started = ContinuousClock.now
func clock() -> String {
    number((ContinuousClock.now - started) / .seconds(1))
}

/// The time of day, to line up with a log of the traffic.
func timeOfDay() -> String {
    let time = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: .now)
    return String(format: "%02d:%02d:%02d.%03d", time.hour ?? 0, time.minute ?? 0, time.second ?? 0,
                  (time.nanosecond ?? 0) / 1_000_000)
}

let test = Task {
    for try await update in SpeedTest.run(server) {
        switch update {
        case .reading(let metric, let reading):
            print("\(number(reading.time).padding(toLength: 7, withPad: " ", startingAt: 0)) s  "
                + "\(metric.rawValue.padding(toLength: 18, withPad: " ", startingAt: 0))"
                + "\(number(reading.value)) \(unit(metric))")
        case .finished(let result):
            printResult(result)
        }
    }
}

if let stopAfter {
    Task {
        try? await Task.sleep(for: .seconds(stopAfter))
        print("stopping at \(clock()) s (\(timeOfDay()))")
        test.cancel()
    }
}

let outcome = await test.result
if test.isCancelled {
    print("stopped at \(clock()) s (\(timeOfDay())); waiting 3 s before exiting")
    try await Task.sleep(for: .seconds(3))
    exit(0)
}
if case .failure(let error) = outcome {
    print("failed at \(clock()) s: \(error)")
    exit(1)
}
