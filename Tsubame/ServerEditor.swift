import SwiftData
import SwiftUI
import TsubameEngine

/// The sheet to add a server or to edit one (spec 3.2 and 3.6).
///
/// The app asks only that an address is a web address with a host, and that a
/// server in Apple's format uses `https`. The rest it asks the system, by
/// trying the server with one request before keeping it (`Server.check()`):
/// whether plain HTTP is allowed at the address, whether the server answers,
/// and whether its certificate can be verified. When the certificate cannot
/// be verified, the user may choose to use the server anyway: the server is
/// then tried again with the mark that its certificate is not checked, and
/// keeps the mark when that succeeds. Only the system decides where it
/// accepts such a certificate.
///
/// An edit that leaves the addresses as they were keeps the server as it is,
/// with its mark. One that changes them tries the server again, from the
/// start.
struct ServerEditor: View {
    /// The server being edited, or nil when the user adds one.
    private let stored: StoredServer?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var draft: ServerDraft
    @State private var addressProblem: ServerDraft.Problem?
    @State private var checkFailure: CheckFailure?
    /// The request that tries the server, from Add until it fails, or until
    /// the sheet closes once the server is kept: Add stays off meanwhile, so
    /// that a second tap while the sheet closes cannot keep the server twice.
    @State private var check: Task<Void, Never>?
    @State private var saveFailed = false

    init(editing stored: StoredServer? = nil) {
        self.stored = stored
        _draft = State(initialValue: stored.map { ServerDraft($0.server) } ?? ServerDraft())
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        Picker(selection: $draft.kind) {
                            ForEach(ServerKind.allCases, id: \.self) { kind in
                                Text(kind.name).tag(kind)
                            }
                        } label: {
                            Text("Type", comment: "In the sheet to add or edit a server: the label of the choice of the kind of server, such as LibreSpeed.")
                        }
                    }
                    addressSections
                    if keepsMark {
                        Section {
                            CertificateNotCheckedRow()
                        }
                    }
                }
                .disabled(check != nil)
                progressSection
            }
            .formStyle(.grouped)
            // Why the request failed, in an alert, which neither a short
            // window nor the keyboard can hide. For a certificate that can't
            // be verified it holds the choice to use the server anyway.
            .alert(
                checkFailure.map { Text($0.title) } ?? Text(verbatim: ""),
                isPresented: Binding {
                    checkFailure != nil
                } set: { isPresented in
                    if !isPresented {
                        checkFailure = nil
                    }
                },
                presenting: checkFailure
            ) { failure in
                if failure.offersUseAnyway {
                    Button(role: .cancel) {}
                    Button {
                        save(skippingCertificateCheck: true)
                    } label: {
                        Text("Use Anyway", comment: "In the alert shown when the server's certificate could not be verified: the button that uses the server anyway, without checking its certificate.")
                    }
                }
            } message: { failure in
                Text(failure.message)
            }
            .onSubmit {
                if canSave {
                    save()
                }
            }
            .navigationTitle(stored == nil
                ? Text("Add Server", comment: "The title of the sheet in which the user adds a server.")
                : Text("Edit Server", comment: "The title of the sheet in which the user edits a server."))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        save()
                    } label: {
                        if stored == nil {
                            Text("Add", comment: "The button that adds the server, in the sheet to add a server. The app first tries the server.")
                        } else {
                            Text("Save", comment: "The button that saves the server, in the sheet to edit a server. The app first tries the server when its addresses changed.")
                        }
                    }
                    .disabled(!canSave)
                }
            }
        }
        #if os(macOS)
        // A sheet on the Mac takes the size of its content, and a form has
        // none of its own.
        .frame(minWidth: 460, minHeight: 380)
        #endif
        // What the app said about the addresses before is no longer true
        // once they change.
        .onChange(of: draft) {
            addressProblem = nil
            checkFailure = nil
        }
        // Closing the sheet, with Cancel or in any other way, stops the
        // request.
        .onDisappear {
            check?.cancel()
        }
        .alert(
            Text("Couldn't Save Server", comment: "The title of the alert shown when a server the user added or edited cannot be saved."),
            isPresented: $saveFailed
        ) {}
    }

    /// A section for each address of the kind, with the address's label above
    /// it and, below it, what is wrong with it or how to find it.
    @ViewBuilder
    private var addressSections: some View {
        let labels = draft.kind.addressLabels
        ForEach(labels.indices, id: \.self) { index in
            Section {
                TextField(text: $draft.addresses[index], prompt: Text(verbatim: "https://speed.example.com/")) {
                    Text(labels[index])
                }
                // The label is the section's header; VoiceOver still reads
                // it on the field, which hiding the label would take away.
                .labelsHidden()
                .accessibilityLabel(Text(labels[index]))
                .autocorrectionDisabled()
                .textContentType(.URL)
                #if !os(macOS)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                #endif
            } header: {
                Text(labels[index])
            } footer: {
                if let addressProblem, addressProblem.index == index {
                    Text(addressProblem.message)
                } else if index == labels.count - 1, let hint = draft.kind.addressHint {
                    Text(hint)
                }
            }
        }
    }

    /// While the server is tried, a sign that it is.
    @ViewBuilder
    private var progressSection: some View {
        if check != nil {
            Section {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Trying the server…", comment: "In the sheet to add or edit a server: shown while the app makes one request to the server, before keeping it.")
                }
            }
        }
    }

    private var canSave: Bool {
        draft.isComplete && check == nil
    }

    /// Whether the server being edited keeps its mark: it has the mark, and
    /// its addresses are as they were, so saving does not try it again.
    private var keepsMark: Bool {
        guard let stored, stored.server.skipsCertificateCheck else { return false }
        return (try? draft.server())?.kind == stored.server.kind
    }

    /// Tries the server the user entered, and keeps it when the request
    /// succeeds.
    private func save(skippingCertificateCheck: Bool = false) {
        var server: Server
        do {
            server = try draft.server()
        } catch {
            addressProblem = error
            return
        }
        if let stored, stored.server.kind == server.kind {
            dismiss()
            return
        }
        server.skipsCertificateCheck = skippingCertificateCheck
        checkFailure = nil
        check = Task {
            do {
                try await server.check()
                keep(server)
            } catch is CancellationError {
            } catch {
                checkFailure = CheckFailure(
                    failure: error as? TestFailure ?? .unreachable,
                    skippedCertificateCheck: skippingCertificateCheck
                )
                check = nil
            }
        }
    }

    /// Saves the server and closes the sheet. If it cannot be saved, the sheet
    /// stays, and Add can be tried again.
    private func keep(_ server: Server) {
        if let stored {
            stored.server = server
        } else {
            modelContext.insert(StoredServer(server))
        }
        do {
            try modelContext.save()
            dismiss()
        } catch {
            modelContext.rollback()
            saveFailed = true
            check = nil
        }
    }
}

/// What the user enters in the sheet to add or edit a server: a kind of
/// server, and the text of its addresses.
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
                LocalizedStringResource("Enter a web address that starts with http:// or https://.", comment: "Below an address in the sheet to add or edit a server, when the address is not a web address with a host.")
            case .needsHTTPS:
                LocalizedStringResource("A server in Apple's format needs an address that starts with https://.", comment: "Below the settings address in the sheet to add or edit a server, when the address of a server in Apple's format does not use HTTPS.")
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

private extension ServerKind {
    /// How to find the address of a server of this kind, below its address.
    var addressHint: LocalizedStringResource? {
        switch self {
        case .appleFormat:
            LocalizedStringResource("The address of the server's settings file.", comment: "Below the settings address in the sheet to add or edit a server in Apple's format.")
        case .libreSpeed, .openSpeedTest:
            LocalizedStringResource("The address of the server's page, as you open it in a browser.", comment: "Below the address in the sheet to add or edit a LibreSpeed or OpenSpeedTest server.")
        case .anyAddress:
            nil
        }
    }
}

/// Why trying a server failed, as the sheet's alert says it.
private struct CheckFailure: Equatable {
    let failure: TestFailure
    /// Whether the request was made with the mark that the certificate is
    /// not checked.
    let skippedCertificateCheck: Bool

    /// Whether the user can choose to use the server anyway: its certificate
    /// could not be verified, and the mark has not been tried.
    var offersUseAnyway: Bool {
        failure == .certificateNotVerified && !skippedCertificateCheck
    }

    var title: LocalizedStringResource {
        switch failure {
        case .unreachable:
            LocalizedStringResource("Couldn't Reach the Server", comment: "The title of the alert shown when the app tried a server the user added or edited, and the server could not be reached.")
        case .plainHTTPRefused:
            LocalizedStringResource("This Address Needs HTTPS", comment: "The title of the alert shown when the system refused plain HTTP for the address of a server the user added or edited.")
        case .certificateNotVerified where skippedCertificateCheck:
            LocalizedStringResource("Certificate Refused", comment: "The title of the alert shown when the user chose to use a server whose certificate could not be verified, and the system refused the certificate again.")
        case .certificateNotVerified:
            LocalizedStringResource("Can't Verify the Server's Certificate", comment: "The title of the alert shown when the certificate of a server the user added or edited could not be verified. The alert offers Use Anyway.")
        case .wrongAnswer:
            LocalizedStringResource("Unexpected Answer", comment: "The title of the alert shown when a server the user added or edited answered with an error, a redirect or an answer that is not of its type.")
        }
    }

    var message: LocalizedStringResource {
        switch failure {
        case .unreachable:
            LocalizedStringResource("Check the address, that the server is running and that you are connected, then try again.", comment: "The message of the alert shown when a server the user added or edited could not be reached: the address may be wrong, the server may be down, or the device may have no connection.")
        case .plainHTTPRefused:
            LocalizedStringResource("A server on your local network can use plain HTTP when you give it by its IP address.", comment: "The message of the alert shown when the system refused plain HTTP for the address of a server the user added or edited.")
        case .certificateNotVerified where skippedCertificateCheck:
            LocalizedStringResource("The system accepts a certificate that can't be verified only from a server on your local network, given by its IP address.", comment: "The message of the alert shown when the user chose to use a server whose certificate could not be verified, and the system refused the certificate again.")
        case .certificateNotVerified:
            LocalizedStringResource("You can use the server anyway, and its certificate will then not be checked.", comment: "The message of the alert shown when the certificate of a server the user added or edited could not be verified. Below it are Cancel and Use Anyway.")
        case .wrongAnswer:
            LocalizedStringResource("The server answered, but not as a server of this type does. Check the address and the type.", comment: "The message of the alert shown when a server the user added or edited answered with an error, a redirect or an answer that is not of its type.")
        }
    }
}
