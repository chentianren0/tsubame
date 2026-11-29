import Foundation
import Testing
import TsubameEngine
@testable import Tsubame

/// What the sheet to add or edit a server asks of the addresses the user
/// types (issue 25), and that editing a server without changing it keeps it.
struct ServerDraftTests {
    /// A server in Apple's format needs HTTPS wherever it is: its test needs
    /// HTTP/2, which URLSession uses only over HTTPS (spec 3.2). Nothing else
    /// would catch a plain-HTTP settings address on the local network: the
    /// system allows plain HTTP there, so trying the server would pass.
    @Test func serverInApplesFormatNeedsHTTPS() {
        var draft = ServerDraft()
        draft.kind = .appleFormat
        draft.addresses[0] = "http://192.168.1.10:4043/.well-known/nq"
        #expect(throws: ServerDraft.Problem.needsHTTPS) { try draft.server() }
    }

    /// The app asks that an address is a web address with a host. Without
    /// `http://`, a name with a port reads as an address whose scheme is the
    /// name, and the request would fail as if the server could not be reached.
    @Test(arguments: ["nas.local:8989", "192.168.1.10", "ftp://nas.local/", "https://"])
    func addressThatIsNotAWebAddressIsRefused(_ text: String) {
        var draft = ServerDraft()
        draft.kind = .libreSpeed
        draft.addresses[0] = text
        #expect(throws: ServerDraft.Problem.notAWebAddress(index: 0)) { try draft.server() }
    }

    /// Opening a server in the sheet and saving it unchanged gives the same
    /// server back. Otherwise the app would try the server again, and a
    /// server whose certificate is not checked would lose the user's choice.
    /// The addresses include an IPv6 address with its interface, a path with
    /// an encoded space, and a query.
    @Test(arguments: [
        Server(.appleFormat(settings: URL(string: "https://[fe80::1%25en0]:4043/.well-known/nq")!), skipsCertificateCheck: true),
        Server(.libreSpeed(address: URL(string: "http://192.168.1.10:8989/speed%20test/")!)),
        Server(.openSpeedTest(address: URL(string: "http://nas.local:3000/?lang=en")!)),
        Server(.anyAddress(download: URL(string: "https://speed.example.com/file")!, upload: URL(string: "https://speed.example.com/upload")!)),
    ])
    func unchangedDraftGivesTheServerBack(_ server: Server) throws {
        #expect(try ServerDraft(server).server().kind == server.kind)
    }
}
