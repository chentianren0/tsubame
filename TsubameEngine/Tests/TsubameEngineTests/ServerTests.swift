import Foundation
import Testing
@testable import TsubameEngine

struct ServerTests {
    @Test("Where the simple measurement downloads from", arguments: [
        (Server.Kind.libreSpeed(address: URL(string: "http://127.0.0.1:8989")!),
         "http://127.0.0.1:8989/backend/garbage.php?ckSize=1024"),
        (.libreSpeed(address: URL(string: "http://nas.local/speedtest/")!),
         "http://nas.local/speedtest/backend/garbage.php?ckSize=1024"),
        (.openSpeedTest(address: URL(string: "http://127.0.0.1:3000")!),
         "http://127.0.0.1:3000/downloading"),
        (.openSpeedTest(address: URL(string: "http://192.168.1.2:3000/")!),
         "http://192.168.1.2:3000/downloading"),
        (.anyAddress(download: URL(string: "https://127.0.0.1:4043/large")!,
                     upload: URL(string: "https://127.0.0.1:4043/slurp")!),
         "https://127.0.0.1:4043/large"),
    ])
    func downloadAddress(kind: Server.Kind, expected: String) {
        #expect(kind.downloadAddress?.absoluteString == expected)
    }

    @Test("A server in Apple's format has no download address before its settings are read", arguments: [
        Server.Kind.apple,
        .appleFormat(settings: URL(string: "https://127.0.0.1:4043/.well-known/nq")!),
    ])
    func appleFormatHasNoDownloadAddress(kind: Server.Kind) {
        #expect(kind.downloadAddress == nil)
    }

    @Test("Every kind of server is saved and read back", arguments: [
        Server.apple,
        Server(.appleFormat(settings: URL(string: "https://127.0.0.1:4043/.well-known/nq")!), skipsCertificateCheck: true),
        Server(.libreSpeed(address: URL(string: "http://127.0.0.1:8989")!)),
        Server(.openSpeedTest(address: URL(string: "http://127.0.0.1:3000")!)),
        Server(.anyAddress(download: URL(string: "https://nas.local/large")!,
                           upload: URL(string: "https://nas.local/upload")!),
               skipsCertificateCheck: true),
    ])
    func codable(server: Server) throws {
        let data = try JSONEncoder().encode(server)
        #expect(try JSONDecoder().decode(Server.self, from: data) == server)
    }

    @Test("The saved form of a server")
    func savedForm() throws {
        let server = Server(.anyAddress(download: URL(string: "https://nas.local/large")!,
                                        upload: URL(string: "https://nas.local/upload")!),
                            skipsCertificateCheck: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let json = String(decoding: try encoder.encode(server), as: UTF8.self)
        #expect(json == #"{"kind":{"anyAddress":{"download":"https://nas.local/large","upload":"https://nas.local/upload"}},"skipsCertificateCheck":true}"#)
    }

    @Test("The mark covers the hosts of the server's own addresses, and no other", arguments: [
        (Server(.libreSpeed(address: URL(string: "http://127.0.0.1:8989")!)), []),
        (Server(.libreSpeed(address: URL(string: "https://127.0.0.1:8989")!), skipsCertificateCheck: true), ["127.0.0.1"]),
        (Server(.openSpeedTest(address: URL(string: "https://NAS.local:3000")!), skipsCertificateCheck: true), ["nas.local"]),
        (Server(.libreSpeed(address: URL(string: "https://bücher.local:8989")!), skipsCertificateCheck: true),
         ["xn--bcher-kva.local"]),
        (Server(.anyAddress(download: URL(string: "https://[::1]:4043/large")!,
                            upload: URL(string: "https://192.168.1.2/upload")!),
                skipsCertificateCheck: true), ["::1", "192.168.1.2"]),
        (Server(.appleFormat(settings: URL(string: "https://127.0.0.1:4043/.well-known/nq")!), skipsCertificateCheck: true),
         ["127.0.0.1"]),
        (Server(.apple, skipsCertificateCheck: true), []),
    ] as [(Server, [String])])
    func uncheckedHosts(server: Server, expected: [String]) {
        #expect(server.uncheckedHosts == Set(expected))
    }

    @Test("Apple's servers are built in, and their certificate is checked")
    func apple() {
        #expect(Server.apple.kind == .apple)
        #expect(!Server.apple.skipsCertificateCheck)
    }
}
