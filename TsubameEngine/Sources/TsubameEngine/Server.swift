import Foundation

/// A server to test against (spec 3.2).
public struct Server: Sendable, Codable, Hashable {
    /// The kind of server, with the addresses the user gave for it.
    public enum Kind: Sendable, Codable, Hashable {
        /// Apple's servers, built in. Tested with the Responsiveness test.
        case apple
        /// A server in Apple's format, given by its settings address. Tested with the Responsiveness test.
        case appleFormat(settings: URL)
        /// A LibreSpeed server, given by its address. Tested with the classic test.
        case libreSpeed(address: URL)
        /// An OpenSpeedTest server, given by its address. Tested with the classic test.
        case openSpeedTest(address: URL)
        /// Any server, given by a download address and an upload address. Tested with the classic test.
        case anyAddress(download: URL, upload: URL)
    }

    public var kind: Kind

    /// Whether the server's certificate is not checked.
    ///
    /// The user sets it for a server at a local address whose certificate cannot be verified (spec 3.2).
    public var skipsCertificateCheck: Bool

    public init(_ kind: Kind, skipsCertificateCheck: Bool = false) {
        self.kind = kind
        self.skipsCertificateCheck = skipsCertificateCheck
    }

    /// Apple's servers: the built-in server, and the default.
    public static let apple = Server(.apple)
}

extension Server {
    /// The hosts whose certificates are not checked: those of the server's addresses, if it carries the mark.
    ///
    /// A server that redirects to another host does not pass the mark on to it, and Apple's servers are always checked.
    /// For a server in Apple's format, the host of the addresses in its settings file joins once the file is read (issue 5).
    var uncheckedHosts: Set<String> {
        guard skipsCertificateCheck else { return [] }
        let addresses: [URL] = switch kind {
        case .apple: []
        case .appleFormat(let settings): [settings]
        case .libreSpeed(let address), .openSpeedTest(let address): [address]
        case .anyAddress(let download, let upload): [download, upload]
        }
        // Without percent-encoding: a name typed with non-ASCII letters then comes back in the form the connection uses.
        return Set(addresses.compactMap { $0.host(percentEncoded: false).map(comparableHost) })
    }
}

/// A host in a form that can be compared: in lowercase, and an IPv6 address without its brackets.
func comparableHost(_ host: String) -> String {
    host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
}

extension Server.Kind {
    /// The address the simple measurement downloads from.
    ///
    /// It is nil for a server in Apple's format, whose addresses are in its settings file.
    var downloadAddress: URL? {
        switch self {
        case .apple, .appleFormat:
            nil
        case .libreSpeed(let address):
            // 1024 MiB, the most the server gives. Without `ckSize` a download is only 4 MiB.
            address.appending(path: "backend/garbage.php")
                .appending(queryItems: [URLQueryItem(name: "ckSize", value: "1024")])
        case .openSpeedTest(let address):
            address.appending(path: "downloading")
        case .anyAddress(let download, _):
            download
        }
    }
}
