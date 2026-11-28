// Runs the engine for real: a test against a server, or the request that checks a server when it is added.
//
// The readings go to standard error as they are taken, and the result goes to standard output as JSON, in the form
// that the engine encodes it. The tool is not under App Transport Security, so it reaches plain HTTP addresses that
// the app would refuse.

import Foundation
import TsubameEngine

let usage = """
    usage: tsubame-cli [--check] [--no-certificate-check] <server>

    Runs a test against a server. Its readings go to standard error as they are
    taken, and its result goes to standard output as JSON. Ctrl-C stops the test.

    servers:
      librespeed <address>          a LibreSpeed server, by the address of its page
      openspeedtest <address>       an OpenSpeedTest server, by the address of its page
      address <download> <upload>   any server, by a download and an upload address

    options:
      --check                   make the request that checks a server when it is
                                added, instead of a test
      --no-certificate-check    do not check the certificates of the server's hosts
    """

func log(_ line: String) {
    FileHandle.standardError.write(Data((line + "\n").utf8))
}

/// An http or https address with a host.
func address(_ text: String) -> URL? {
    guard let url = URL(string: text), ["http", "https"].contains(url.scheme), url.host() != nil else { return nil }
    return url
}

/// The server that the arguments give.
func server(from arguments: [String], skipsCertificateCheck: Bool) -> Server? {
    guard let name = arguments.first else { return nil }
    let addresses = arguments.dropFirst().compactMap(address)
    guard addresses.count == arguments.count - 1 else { return nil }
    let kind: Server.Kind
    switch (name, addresses.count) {
    case ("librespeed", 1): kind = .libreSpeed(address: addresses[0])
    case ("openspeedtest", 1): kind = .openSpeedTest(address: addresses[0])
    case ("address", 2): kind = .anyAddress(download: addresses[0], upload: addresses[1])
    default: return nil
    }
    return Server(kind, skipsCertificateCheck: skipsCertificateCheck)
}

extension Metric {
    var unit: String {
        switch self {
        case .downloadSpeed, .uploadSpeed: "Mbit/s"
        case .downloadResponsiveness, .uploadResponsiveness: "RPM"
        default: "ms"
        }
    }
}

/// The local time of day, to the millisecond, to set beside a server's log.
func now() -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm:ss.SSS"
    return formatter.string(from: .now)
}

var arguments = Array(CommandLine.arguments.dropFirst())
let checks = arguments.contains("--check")
let skipsCertificateCheck = arguments.contains("--no-certificate-check")
arguments.removeAll { $0 == "--check" || $0 == "--no-certificate-check" }
guard let server = server(from: arguments, skipsCertificateCheck: skipsCertificateCheck) else {
    log(usage)
    exit(2)
}

if checks {
    do {
        try await server.check()
        print("The server answered.")
        exit(0)
    } catch {
        print("The check failed: \(error)")
        exit(1)
    }
}

let test = Task {
    for try await event in SpeedTest(server: server).run() {
        switch event {
        case .reading(let metric, let reading):
            log(String(format: "%6.2f s  %@  %.2f %@", reading.time, metric.rawValue, reading.value, metric.unit))
        case .finished(let result):
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            print(String(decoding: try encoder.encode(result), as: UTF8.self))
        }
    }
}

// Ctrl-C stops the test, as Stop does in the app.
signal(SIGINT, SIG_IGN)
let interruption = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
interruption.setEventHandler {
    log("\(now())  Stopping the test.")
    test.cancel()
}
interruption.resume()

do {
    try await test.value
} catch {
    log("The test failed: \(error)")
    exit(1)
}
if test.isCancelled {
    // The tool stays a moment after a stop, as the app goes on running after Stop, so that whatever the engine still
    // sent or received after the stop could be seen from outside.
    log("\(now())  Stopped, with no result.")
    try? await Task.sleep(for: .seconds(2))
    exit(130)
}
