// Runs a test against a server and prints its readings and its result.
//
// The tool is not under App Transport Security, so it reaches plain HTTP addresses that the app refuses.

import Foundation
import TsubameEngine

let usage = """
    usage: tsubame-cli [--no-certificate-check] <server>

    Runs a test against a server and prints its readings and its result.

    servers:
      librespeed <address>              a LibreSpeed server
      openspeedtest <address>           an OpenSpeedTest server
      address <download> <upload>       any server, given by a download and an upload address
      apple                             Apple's servers
      apple-format <settings-address>   a server in Apple's format

    options:
      --no-certificate-check            do not check the server's certificate
    """

func say(_ line: String) {
    FileHandle.standardOutput.write(Data((line + "\n").utf8))
}

func fail(_ message: String, status: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(status)
}

/// An http or https address with a host, or nil.
func address(_ text: String) -> URL? {
    guard let url = URL(string: text), ["http", "https"].contains(url.scheme), url.host() != nil else { return nil }
    return url
}

func kind(from arguments: [String]) -> Server.Kind? {
    guard let name = arguments.first else { return nil }
    let addresses = arguments.dropFirst().compactMap(address)
    guard addresses.count == arguments.count - 1 else { return nil }
    switch (name, addresses.count) {
    case ("librespeed", 1): return .libreSpeed(address: addresses[0])
    case ("openspeedtest", 1): return .openSpeedTest(address: addresses[0])
    case ("address", 2): return .anyAddress(download: addresses[0], upload: addresses[1])
    case ("apple", 0): return .apple
    case ("apple-format", 1): return .appleFormat(settings: addresses[0])
    default: return nil
    }
}

extension Metric {
    var label: String {
        switch self {
        case .downloadSpeed: "download speed"
        case .uploadSpeed: "upload speed"
        case .ping: "ping"
        case .jitter: "jitter"
        case .downloadBusyPing: "ping while downloading"
        case .uploadBusyPing: "ping while uploading"
        case .downloadResponsiveness: "download responsiveness"
        case .downloadTCPHandshake: "TCP handshake while downloading"
        case .downloadTLSHandshake: "TLS handshake while downloading"
        case .downloadNewConnectionRequest: "request on a new connection while downloading"
        case .downloadLoadConnectionRequest: "request on a load connection while downloading"
        case .uploadResponsiveness: "upload responsiveness"
        case .uploadTCPHandshake: "TCP handshake while uploading"
        case .uploadTLSHandshake: "TLS handshake while uploading"
        case .uploadNewConnectionRequest: "request on a new connection while uploading"
        case .uploadLoadConnectionRequest: "request on a load connection while uploading"
        case .idleDelay: "idle delay"
        case .idleTCPHandshake: "idle TCP handshake"
        case .idleTLSHandshake: "idle TLS handshake"
        case .idleRequest: "idle request"
        }
    }

    var unit: String {
        switch self {
        case .downloadSpeed, .uploadSpeed: "Mbit/s"
        case .downloadResponsiveness, .uploadResponsiveness: "RPM"
        default: "ms"
        }
    }
}

func describe(_ server: Server) -> String {
    let description = switch server.kind {
    case .apple: "Apple's servers"
    case .appleFormat(let settings): "Apple's format, settings at \(settings.absoluteString)"
    case .libreSpeed(let address): "LibreSpeed at \(address.absoluteString)"
    case .openSpeedTest(let address): "OpenSpeedTest at \(address.absoluteString)"
    case .anyAddress(let download, let upload):
        "download from \(download.absoluteString), upload to \(upload.absoluteString)"
    }
    return server.skipsCertificateCheck ? description + " (certificate not checked)" : description
}

func describe(_ error: any Error) -> String {
    switch error {
    case TestError.httpStatus(let status):
        return "The server answered with HTTP status \(status)."
    case TestError.unsupportedServer:
        return "The test for servers in Apple's format is not built yet."
    default:
        let error = error as NSError
        return "\(error.localizedDescription) (\(error.domain) \(error.code))"
    }
}

func printResult(_ result: TestResult) {
    say("")
    say("Result")
    say("  server     \(describe(result.server))")
    say("  date       \(result.date.formatted(.iso8601))")
    say("  duration   \(String(format: "%.1f", result.duration)) s")
    say("  received   \(result.bytesReceived) bytes")
    say("  sent       \(result.bytesSent) bytes")
    for metric in Metric.allCases {
        guard let measured = result.metrics[metric] else { continue }
        let value = measured.value.map { "\(String(format: "%.1f", $0)) \(metric.unit)" } ?? "no value"
        let confidence = measured.confidence.map { ", confidence \($0.rawValue)" } ?? ""
        say("  \(metric.label): \(value) from \(measured.readings.count) readings\(confidence)")
    }
}

var arguments = Array(CommandLine.arguments.dropFirst())
let skipsCertificateCheck = arguments.contains("--no-certificate-check")
arguments.removeAll { $0 == "--no-certificate-check" }
guard let kind = kind(from: arguments) else { fail(usage, status: 2) }
let server = Server(kind, skipsCertificateCheck: skipsCertificateCheck)

say("Testing \(describe(server))")
do {
    for try await event in SpeedTest(server: server).run() {
        switch event {
        case .reading(let metric, let reading):
            say("\(String(format: "%5.1f", reading.time)) s  \(metric.label)  "
                + "\(String(format: "%.1f", reading.value)) \(metric.unit)")
        case .finished(let result):
            printResult(result)
        }
    }
} catch {
    fail("The test failed: \(describe(error))", status: 1)
}
