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

/// The addresses that the classic test uses.
struct ClassicAddresses: Sendable, Hashable {
    /// The address that the download requests ask for.
    var download: URL
    /// The address that the upload requests send their bodies to.
    var upload: URL
    /// The server's own small request, the one its ping uses.
    var ping: SmallRequest

    /// The address that the load requests of a direction go to.
    func load(_ direction: Direction) -> URL {
        switch direction {
        case .download: download
        case .upload: upload
        }
    }
}

/// A request that moves almost no data, made to time it or to check that a server answers.
struct SmallRequest: Sendable, Hashable {
    var address: URL
    /// Whether it asks for the headers only. Otherwise it asks for the whole answer.
    var headersOnly: Bool
}

extension Server {
    /// Apple's settings address (spec 6).
    static let appleSettings = URL(string: "https://mensura.cdn-apple.com/api/v1/gm/config")!

    /// The addresses of the classic test, for the servers it is made for: LibreSpeed, OpenSpeedTest and any address.
    ///
    /// LibreSpeed and OpenSpeedTest are conveniences on top of any address: the user gives the address of the page
    /// they open in a browser, path included, and the engine resolves the paths it knows against it.
    var classicAddresses: ClassicAddresses? {
        switch kind {
        case .apple, .appleFormat:
            return nil
        case .libreSpeed(let page):
            // `ckSize=1024` asks for 1024 MiB, the most the server gives. Without it a download is only 4 MiB.
            let empty = page.resolving("backend/empty.php")
            return ClassicAddresses(
                download: page.resolving("backend/garbage.php?ckSize=1024"),
                upload: empty,
                ping: SmallRequest(address: empty, headersOnly: false)
            )
        case .openSpeedTest(let page):
            // Its ping is a request for the headers only of `upload`.
            let upload = page.resolving("upload")
            return ClassicAddresses(
                download: page.resolving("downloading"),
                upload: upload,
                ping: SmallRequest(address: upload, headersOnly: true)
            )
        case .anyAddress(let download, let upload):
            // It has no ping address: its ping is a request for the headers only of the download address.
            return ClassicAddresses(
                download: download,
                upload: upload,
                ping: SmallRequest(address: download, headersOnly: true)
            )
        }
    }

    /// The server's own small request: the one its ping uses, and for a server in Apple's format a request for its
    /// settings address.
    var smallRequest: SmallRequest {
        switch kind {
        case .apple:
            SmallRequest(address: Self.appleSettings, headersOnly: false)
        case .appleFormat(let settings):
            SmallRequest(address: settings, headersOnly: false)
        case .libreSpeed, .openSpeedTest, .anyAddress:
            classicAddresses!.ping
        }
    }

    /// The hosts whose certificates are not checked: when the server carries the mark, those of its own addresses.
    ///
    /// Apple's servers are always checked. For a server in Apple's format, the hosts of the addresses in its
    /// settings file join once the file is read (#24).
    var uncheckedHosts: Set<String> {
        guard skipsCertificateCheck else { return [] }
        let addresses: [URL] = switch kind {
        case .apple: []
        case .appleFormat(let settings): [settings]
        case .libreSpeed(let page), .openSpeedTest(let page): [page]
        case .anyAddress(let download, let upload): [download, upload]
        }
        // Without percent-encoding: a name typed with letters outside ASCII is then in the form the connection uses.
        return Set(addresses.compactMap { $0.host(percentEncoded: false) })
    }
}

private extension URL {
    /// A path resolved against this address, as a browser resolves a link on the page at this address.
    func resolving(_ path: String) -> URL {
        URL(string: path, relativeTo: self)!.absoluteURL
    }
}
