import SwiftData
import SwiftUI
import TsubameEngine

/// The page that adds a server, or edits or removes one, inside the Servers
/// sheet (spec 3.2, issue 69).
///
/// The user chooses a type and gives its addresses. What the app asks of an
/// address is `ServerDraft`'s: an address it refuses says why below its field,
/// before anything is tried. Then the server is tried with one request before
/// it is kept (`Server.check()`). Meanwhile the page says so and its fields
/// are dimmed, and Cancel stops the request. When the request fails, an alert
/// says why, in the words of a failed test (`CheckFailure`). When the
/// certificate can't be verified, the alert offers Use Anyway: the server is
/// tried again without the check, and keeps the mark when that works.
///
/// An edit that leaves the addresses as they were keeps the server as it is,
/// with any mark, and tries nothing. A server that was just added is chosen.
/// A removed server that was chosen leaves Apple's servers chosen, by the rule
/// of `ChosenServer`.
///
/// In a sheet, the page cannot be swiped or tapped away while it holds a
/// change or a server is being tried: what was typed would be lost. Back,
/// Cancel and Done stay the ways out.
struct ServerEditor: View {
    /// The server being edited, or nil when the user adds one.
    private let stored: StoredServer?
    /// The short name of the server being edited, read once as its page
    /// opens. The question before removal names it, and the question's title
    /// is built again while the server is being removed, when the removed
    /// server can no longer be read.
    private let name: String
    /// What the page held when it opened, to tell whether it holds a change.
    private let opened: ServerDraft

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage(StoredServer.chosenKey) private var chosenID = ""

    @State private var draft: ServerDraft
    /// What is wrong with an address, below it until the addresses change.
    @State private var problem: ServerDraft.Problem?
    /// Why the last request failed, in the alert.
    @State private var failure: CheckFailure?
    /// The request that tries the server, from Add until it fails or is
    /// stopped, or until the page closes once the server is kept: Add stays
    /// off meanwhile, so that a second tap cannot keep the server twice.
    @State private var trial: Task<Void, Never>?
    @State private var asksToRemove = false
    @State private var saveFailed = false
    @State private var removeFailed = false

    init(editing stored: StoredServer? = nil) {
        self.stored = stored
        name = stored?.server.shortName ?? ""
        opened = stored.map { ServerDraft($0.server) } ?? ServerDraft()
        _draft = State(initialValue: opened)
    }

    var body: some View {
        let isTrying = trial != nil
        Form {
            Group {
                Section {
                    Picker(selection: $draft.kind) {
                        ForEach(ServerKind.allCases, id: \.self) { kind in
                            Text(kind.name).tag(kind)
                        }
                    } label: {
                        Text("Type", comment: "On the page that adds or edits a server: the label of the choice of the kind of server, such as LibreSpeed.")
                    }
                }
                addresses
            }
            .disabled(isTrying)

            if isTrying {
                Section {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Trying the server…", comment: "On the page that adds or edits a server: shown while the app makes one request to the server, before keeping it. Cancel stops it.")
                    }
                    .foregroundStyle(.secondary)
                }
            }

            if stored != nil {
                Section {
                    Button(role: .destructive) {
                        asksToRemove = true
                    } label: {
                        Text(Self.removeServer)
                    }
                    .confirmationDialog(
                        Text("Remove “\(name)”?", comment: "The question before a server is removed, from its page. The name is the server's short name, such as nas.local:8989."),
                        isPresented: $asksToRemove,
                        titleVisibility: .visible
                    ) {
                        Button(role: .destructive) {
                            remove()
                        } label: {
                            Text(Self.removeServer)
                        }
                    } message: {
                        Text("The results of tests against it stay in History.", comment: "The message of the question before a server is removed: a result keeps its own copy of its server.")
                    }
                }
                .disabled(isTrying)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text(stored == nil ? Self.addServer : Self.editServer))
        .toolbarTitleDisplayMode(.inline)
        // While the server is tried, Cancel takes the place of the way back.
        .navigationBarBackButtonHidden(isTrying)
        .toolbar {
            if isTrying {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) {
                        trial?.cancel()
                        trial = nil
                    }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    save()
                } label: {
                    if stored == nil {
                        Text("Add", comment: "The button in the bar of the page that adds a server. The app first tries the server.")
                    } else {
                        Text("Save", comment: "The button in the bar of the page that edits a server. The app first tries the server when its addresses changed.")
                    }
                }
                .disabled(!draft.isComplete || isTrying)
            }
        }
        // Why the request failed, in an alert, which neither the keyboard nor
        // a short window can hide. For a certificate that can't be verified
        // it holds the choice to use the server anyway.
        .alert(
            failure.map { Text($0.title) } ?? Text(verbatim: ""),
            isPresented: Binding {
                failure != nil
            } set: { isPresented in
                if !isPresented {
                    failure = nil
                }
            },
            presenting: failure
        ) { failure in
            if failure.offersUseAnyway {
                Button(role: .cancel) {}
                Button {
                    save(skippingCertificateCheck: true)
                } label: {
                    Text("Use Anyway", comment: "In the alert shown when the certificate of a server the user added or edited could not be verified: the button that uses the server anyway, without checking its certificate.")
                }
            }
        } message: { failure in
            Text(failure.message)
        }
        // The title alone: the system's error text is not written for the
        // user.
        .alert(
            Text("Couldn't Save Server", comment: "The title of the alert shown when a server the user added or edited cannot be saved."),
            isPresented: $saveFailed
        ) {}
        .alert(
            Text("Couldn't Remove Server", comment: "The title of the alert shown when a server cannot be removed."),
            isPresented: $removeFailed
        ) {}
        .onSubmit {
            if draft.isComplete && !isTrying {
                save()
            }
        }
        // What the page said about the addresses is no longer true once they
        // change.
        .onChange(of: draft) {
            problem = nil
        }
        .interactiveDismissDisabled(isTrying || draft != opened)
        // Leaving the page in any way stops the request.
        .onDisappear {
            trial?.cancel()
        }
    }

    /// A section for each address of the kind: the address's label above it,
    /// and below it the kind's hint, then what is wrong with the address.
    private var addresses: some View {
        let labels = draft.kind.addressLabels
        return ForEach(labels.indices, id: \.self) { index in
            Section {
                TextField(text: $draft.addresses[index], prompt: Text(verbatim: "https://speed.example.com/")) {
                    Text(labels[index])
                }
                // The label is the section's header. VoiceOver still reads it
                // on the field, which hiding the label would take away.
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
                let problem = problem.flatMap { $0.index == index ? $0 : nil }
                if draft.kind.addressHint != nil || problem != nil {
                    VStack(alignment: .leading, spacing: 4) {
                        if let hint = draft.kind.addressHint {
                            Text(hint)
                        }
                        if let problem {
                            Text(problem.message)
                                .foregroundStyle(.red)
                        }
                    }
                }
            }
        }
    }

    /// Tries the server the user entered, and keeps it when the request
    /// succeeds.
    private func save(skippingCertificateCheck: Bool = false) {
        var server: Server
        do {
            server = try draft.server()
        } catch {
            problem = error
            return
        }
        if let stored, stored.server.kind == server.kind {
            dismiss()
            return
        }
        server.skipsCertificateCheck = skippingCertificateCheck
        let tried = server
        failure = nil
        trial = Task {
            do {
                try await tried.check()
                // Cancel may come between the answer and this moment.
                guard !Task.isCancelled else { return }
                keep(tried)
            } catch {
                guard !Task.isCancelled else { return }
                failure = CheckFailure(failure: error as? TestFailure ?? .unreachable, server: tried)
                trial = nil
            }
        }
    }

    /// Saves the server and closes the page. A server that was added is
    /// chosen. If it cannot be saved, the page stays, and Add can be tried
    /// again.
    private func keep(_ server: Server) {
        var added: StoredServer?
        if let stored {
            stored.server = server
        } else {
            let new = StoredServer(server)
            modelContext.insert(new)
            added = new
        }
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            saveFailed = true
            trial = nil
            return
        }
        if let added {
            chosenID = added.id.uuidString
        }
        dismiss()
    }

    /// Removes the server and closes the page. A result keeps its own copy of
    /// its server, so History does not change (spec 3.5).
    private func remove() {
        guard let stored else { return }
        modelContext.delete(stored)
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            removeFailed = true
            return
        }
        dismiss()
    }
}

extension ServerEditor {
    static let addServer = LocalizedStringResource("Add Server", comment: "The last row of the list of servers, which opens the page that adds a server, and that page's title.")
    static let editServer = LocalizedStringResource("Edit Server", comment: "The title of the page that edits or removes a server the user added, and what VoiceOver says of the info button that opens it.")
    static let removeServer = LocalizedStringResource("Remove Server", comment: "At the bottom of the page of a server the user added: the button that removes the server, and the same button in the question that follows.")
}
