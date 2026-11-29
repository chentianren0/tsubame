import SwiftUI
import TsubameEngine

/// A kind of server that the user adds (spec 3.2), without its addresses: the
/// choice in the sheet to add or edit a server, and the names of a server's
/// kind and addresses wherever they are shown.
nonisolated enum ServerKind: CaseIterable {
    case appleFormat
    case libreSpeed
    case openSpeedTest
    case anyAddress

    /// The kind of a server, or nil for Apple's servers, which are built in.
    init?(_ kind: Server.Kind) {
        switch kind {
        case .apple: return nil
        case .appleFormat: self = .appleFormat
        case .libreSpeed: self = .libreSpeed
        case .openSpeedTest: self = .openSpeedTest
        case .anyAddress: self = .anyAddress
        }
    }

    /// The kind, as the spec's list of servers names it.
    var name: LocalizedStringResource {
        switch self {
        case .appleFormat:
            LocalizedStringResource("Own server in Apple's format", comment: "A kind of server: a server the user runs that speaks Apple's format. Shown on the page of a result's server, in the list of servers, and as a choice of type when the user adds a server.")
        case .libreSpeed:
            LocalizedStringResource("LibreSpeed", comment: "A kind of server: a LibreSpeed server. A product name. Shown on the page of a result's server, in the list of servers, and as a choice of type when the user adds a server.")
        case .openSpeedTest:
            LocalizedStringResource("OpenSpeedTest", comment: "A kind of server: an OpenSpeedTest server. A product name. Shown on the page of a result's server, in the list of servers, and as a choice of type when the user adds a server.")
        case .anyAddress:
            LocalizedStringResource("Any address", comment: "A kind of server: a server given by a download address and an upload address. Shown on the page of a result's server, in the list of servers, and as a choice of type when the user adds a server.")
        }
    }

    /// The labels of the addresses the user gives for a server of this kind,
    /// in the order of the kind's addresses.
    var addressLabels: [LocalizedStringResource] {
        switch self {
        case .appleFormat:
            [LocalizedStringResource("Settings Address", comment: "The address of the settings file of a server in Apple's format: a label on the page of a result's server and in the sheet to add or edit a server.")]
        case .libreSpeed, .openSpeedTest:
            [LocalizedStringResource("Address", comment: "The address of a LibreSpeed or OpenSpeedTest server: a label on the page of a result's server and in the sheet to add or edit a server.")]
        case .anyAddress:
            [LocalizedStringResource("Download Address", comment: "The address the test downloads from: a label on the page of a result's server and in the sheet to add or edit a server."),
             LocalizedStringResource("Upload Address", comment: "The address the test uploads to: a label on the page of a result's server and in the sheet to add or edit a server.")]
        }
    }
}

extension Server {
    /// A short name for the server: Apple, or the host of its address, with
    /// the port when the address gives one, so that servers on one machine
    /// read apart (`nas.local:3000`, `[fe80::1]:8989`).
    var shortName: String {
        switch kind {
        case .apple:
            return String(localized: "Apple", comment: "Apple's servers, as the server of a result in History and on a result's page, and as a server in the server picker on the Test screen.")
        case .appleFormat(let address), .libreSpeed(let address), .openSpeedTest(let address), .anyAddress(let address, _):
            guard let host = address.host(percentEncoded: false) else { return address.absoluteString }
            guard let port = address.port else { return host }
            return host.contains(":") ? "[\(host)]:\(port)" : "\(host):\(port)"
        }
    }

    /// The kind of server, as the spec's list of servers names it (spec 3.2).
    var kindName: LocalizedStringResource {
        ServerKind(kind)?.name ?? LocalizedStringResource("Apple's servers", comment: "A kind of server: the servers Apple runs for its test. Shown on the page of a result's server and in the server picker on the Test screen.")
    }

    /// The addresses the user gave for the server, each with its label.
    var addresses: [(label: LocalizedStringResource, address: URL)] {
        let urls: [URL] = switch kind {
        case .apple: []
        case .appleFormat(let settings): [settings]
        case .libreSpeed(let address), .openSpeedTest(let address): [address]
        case .anyAddress(let download, let upload): [download, upload]
        }
        return Array(zip(ServerKind(kind)?.addressLabels ?? [], urls))
    }

    /// Who sees the user's IP address when they test against the server, and
    /// what happens to their results (spec 2): the same kind of notice for
    /// every server, in agreement with the privacy policy's "Test servers".
    var privacyNotice: LocalizedStringResource {
        switch kind {
        case .apple:
            LocalizedStringResource("Whoever runs the server you reach sees your IP address when you test: Apple, or a company that delivers Apple's content for it. Your results stay on this device.", comment: "The privacy notice for Apple's servers, below the server picker on the Test screen. It must agree with the privacy policy, which says that Apple's test servers are run by Apple and by companies that deliver Apple's content for it.")
        case .appleFormat, .libreSpeed, .openSpeedTest, .anyAddress:
            LocalizedStringResource("Whoever set up this server sees your IP address when you test. Your results stay on this device.", comment: "The privacy notice for a server the user added, below the server picker on the Test screen. It must agree with the privacy policy, which says that a server the user adds is run by whoever set it up.")
        }
    }
}

/// What the app says when a server fails, in the sheet that tries a server
/// before keeping it (issue 25) and on the Test screen (issue 26), so that one
/// kind of failure reads the same in both. The engine gives the kind and holds
/// no text.
extension TestFailure {
    /// The failure's title. A certificate refused for a server whose
    /// certificate is not checked is the system's second refusal: it accepts
    /// such a certificate only at a local address (spec 3.2).
    func title(for server: Server) -> LocalizedStringResource {
        switch self {
        case .unreachable:
            LocalizedStringResource("Couldn't Reach the Server", comment: "The title shown when a server could not be reached: in the alert of the sheet that tries a server the user added or edited, and on the Test screen when a test fails.")
        case .plainHTTPRefused:
            LocalizedStringResource("This Address Needs HTTPS", comment: "The title shown when the system refused plain HTTP for a server's address: in the alert of the sheet that tries a server the user added or edited, and on the Test screen when a test fails.")
        case .certificateNotVerified where server.skipsCertificateCheck:
            LocalizedStringResource("Certificate Refused", comment: "The title shown when the user chose to use a server whose certificate could not be verified, and the system refused the certificate again: in the alert of the sheet that tries a server, and on the Test screen when a test fails.")
        case .certificateNotVerified:
            LocalizedStringResource("Can't Verify the Server's Certificate", comment: "The title shown when a server's certificate could not be verified: in the alert of the sheet that tries a server the user added or edited, which offers Use Anyway, and on the Test screen when a test fails.")
        case .wrongAnswer:
            LocalizedStringResource("Unexpected Answer", comment: "The title shown when a server answered with an error, a redirect or an answer that is not of its type: in the alert of the sheet that tries a server the user added or edited, and on the Test screen when a test fails.")
        }
    }

    /// What the user can check or do. Apple's servers have no address the user
    /// gave, so their messages leave it out: a certificate or an answer that
    /// is wrong there most often comes from a network that wants the user to
    /// sign in, or that stands in for the servers. For a certificate that
    /// can't be verified the sheet offers its own choice, to use the server
    /// anyway.
    func message(for server: Server) -> LocalizedStringResource {
        let isBuiltIn = ServerKind(server.kind) == nil
        switch self {
        case .unreachable where isBuiltIn:
            return LocalizedStringResource("Check that you are connected, then try again.", comment: "On the Test screen, when a test against Apple's servers failed because they could not be reached: the device may have no connection.")
        case .unreachable:
            return LocalizedStringResource("Check the address, that the server is running and that you are connected, then try again.", comment: "Shown when a server the user added could not be reached, in the alert of the sheet that tries it and on the Test screen when a test fails: the address may be wrong, the server may be down, or the device may have no connection.")
        case .plainHTTPRefused:
            return LocalizedStringResource("A server on your local network can use plain HTTP when you give it by its IP address.", comment: "Shown when the system refused plain HTTP for a server's address, in the alert of the sheet that tries a server the user added or edited, and on the Test screen when a test fails.")
        case .certificateNotVerified where server.skipsCertificateCheck:
            return LocalizedStringResource("The system accepts a certificate that can't be verified only from a server on your local network, given by its IP address.", comment: "Shown when the user chose to use a server whose certificate could not be verified, and the system refused the certificate again: in the alert of the sheet that tries a server, and on the Test screen when a test fails.")
        case .certificateNotVerified where isBuiltIn, .wrongAnswer where isBuiltIn:
            return LocalizedStringResource("Sign in to the network if it asks you to, or use another network, then try again.", comment: "On the Test screen, when a test against Apple's servers failed because their certificate could not be verified or they answered wrongly: most often the network shows a sign-in page first, or stands between the device and the servers.")
        case .certificateNotVerified:
            return LocalizedStringResource("Check the server's certificate. A server on your local network, given by its IP address, can be used without the check: remove it and add it again.", comment: "On the Test screen, when the certificate of a server the user added could not be verified, though it could when the server was added. Adding the server again offers to use it without checking its certificate, which the system allows only for a server on the local network.")
        case .wrongAnswer:
            return LocalizedStringResource("The server answered, but not as a server of this type does. Check the address and the type.", comment: "Shown when a server the user added answered with an error, a redirect or an answer that is not of its type: in the alert of the sheet that tries it, and on the Test screen when a test fails.")
        }
    }
}

/// The row that says that a server's certificate is not checked, as the user
/// chose: on the page of a result's server, and in the sheet to edit a server.
struct CertificateNotCheckedRow: View {
    var body: some View {
        LabeledContent {
            Text("Not Checked", comment: "The server's certificate is not checked, as the user chose: on the page of a result's server, and in the sheet to edit a server.")
        } label: {
            Text("Certificate", comment: "A row on the page of a result's server and in the sheet to edit a server: whether the server's certificate is checked.")
        }
    }
}
