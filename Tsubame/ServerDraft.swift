import Foundation
import TsubameEngine

/// What the user enters to add or edit a server (spec 3.2): a kind of server,
/// and the text of its addresses.
///
/// The app asks only that an address is a web address with a host, and that a
/// server in Apple's format uses `https`. The rest it asks the system, by
/// trying the server with one request before keeping it (`Server.check()`),
/// and says why when that fails (`CheckFailure`). An edit that leaves the
/// addresses as they were keeps the server as it is, with any mark that its
/// certificate is not checked; one that changes them tries the server again,
/// from the start.
nonisolated struct ServerDraft: Equatable {
    var kind = ServerKind.appleFormat
    /// The text of the addresses, in the order of the kind's labels: the
    /// settings address, the server's address, or the download address and
    /// the upload address. Each keeps its text when the user changes the kind.
    var addresses = ["", ""]

    init() {}

    init(_ server: Server) {
        switch server.kind {
        case .apple:
            preconditionFailure("Apple's servers are built in, and never edited.")
        case .appleFormat(let settings):
            kind = .appleFormat
            addresses[0] = settings.absoluteString
        case .libreSpeed(let address):
            kind = .libreSpeed
            addresses[0] = address.absoluteString
        case .openSpeedTest(let address):
            kind = .openSpeedTest
            addresses[0] = address.absoluteString
        case .anyAddress(let download, let upload):
            kind = .anyAddress
            addresses = [download.absoluteString, upload.absoluteString]
        }
    }

    /// Whether every address of the kind has some text.
    var isComplete: Bool {
        addresses.prefix(kind.addressLabels.count).allSatisfy {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// The server, when its addresses are what the app asks of them: web
    /// addresses with a host, and for a server in Apple's format, `https`,
    /// because its test needs HTTP/2, which URLSession uses only over HTTPS.
    /// Whether plain HTTP is allowed at an address is the system's decision,
    /// which trying the server asks.
    func server() throws(Problem) -> Server {
        switch kind {
        case .appleFormat:
            let settings = try Self.webAddress(at: 0, in: addresses)
            guard settings.scheme?.lowercased() == "https" else { throw .needsHTTPS }
            return Server(.appleFormat(settings: settings))
        case .libreSpeed:
            return Server(.libreSpeed(address: try Self.webAddress(at: 0, in: addresses)))
        case .openSpeedTest:
            return Server(.openSpeedTest(address: try Self.webAddress(at: 0, in: addresses)))
        case .anyAddress:
            return Server(.anyAddress(
                download: try Self.webAddress(at: 0, in: addresses),
                upload: try Self.webAddress(at: 1, in: addresses)
            ))
        }
    }

    /// What is wrong with an address.
    enum Problem: Error, Equatable {
        /// The address at this index is not a web address with a host.
        case notAWebAddress(index: Int)
        /// The settings address of a server in Apple's format does not use
        /// `https`.
        case needsHTTPS

        /// The index of the address it is about.
        var index: Int {
            switch self {
            case .notAWebAddress(let index): index
            case .needsHTTPS: 0
            }
        }

        var message: LocalizedStringResource {
            switch self {
            case .notAWebAddress:
                LocalizedStringResource("Enter a web address that starts with http:// or https://.", comment: "Below an address on the page that adds or edits a server, in the Servers sheet, when the address is not a web address with a host.")
            case .needsHTTPS:
                LocalizedStringResource("A server in Apple's format needs an address that starts with https://.", comment: "Below the settings address on the page that adds or edits a server, in the Servers sheet, when the address of a server in Apple's format does not use HTTPS.")
            }
        }
    }

    private static func webAddress(at index: Int, in addresses: [String]) throws(Problem) -> URL {
        guard let url = URL(string: addresses[index].trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host(percentEncoded: false), !host.isEmpty
        else { throw .notAWebAddress(index: index) }
        return url
    }
}

extension ServerKind {
    /// How to find the address of a server of this kind, below its address.
    var addressHint: LocalizedStringResource? {
        switch self {
        case .appleFormat:
            LocalizedStringResource("The address of the server's settings file.", comment: "Below the settings address on the page that adds or edits a server in Apple's format, in the Servers sheet.")
        case .libreSpeed, .openSpeedTest:
            LocalizedStringResource("The address of the server's page, as you open it in a browser.", comment: "Below the address on the page that adds or edits a LibreSpeed or OpenSpeedTest server, in the Servers sheet.")
        case .anyAddress:
            nil
        }
    }
}

/// Why trying a server before keeping it failed, as the app says it: in the
/// words of a test that fails (`TestFailure.title(for:)`), so that one kind of
/// failure reads the same in both.
///
/// When the server's certificate cannot be verified, the user may choose to
/// use the server anyway: it is then tried again with the mark that its
/// certificate is not checked, and keeps the mark when that succeeds. Only the
/// system decides where it accepts such a certificate (spec 3.2).
struct CheckFailure: Equatable {
    let failure: TestFailure
    /// The server as it was tried: with the mark that its certificate is not
    /// checked, when the user chose to use it anyway.
    let server: Server

    /// Whether the user can choose to use the server anyway: its certificate
    /// could not be verified, and the mark has not been tried.
    var offersUseAnyway: Bool {
        failure == .certificateNotVerified && !server.skipsCertificateCheck
    }

    var title: LocalizedStringResource {
        failure.title(for: server)
    }

    var message: LocalizedStringResource {
        if offersUseAnyway {
            LocalizedStringResource("You can use the server anyway, and its certificate will then not be checked.", comment: "The message of the alert shown when the certificate of a server the user added or edited could not be verified. Below it are Cancel and Use Anyway.")
        } else {
            failure.message(for: server)
        }
    }
}
