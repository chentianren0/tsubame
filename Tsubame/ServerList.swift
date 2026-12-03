import SwiftData
import SwiftUI
import TsubameEngine

/// The list of servers (spec 3.2 and 3.6, issue 69): where the server to test
/// against is chosen, and where the user adds, edits and removes servers. The
/// Servers sheet holds it, and on iPhone and iPad so does Settings, as a page
/// of its own.
///
/// It lists the servers as the system lists Wi-Fi networks: Apple's servers
/// first, then the user's in the order they were added, each with its kind
/// below its name, and the chosen one with a checkmark. A tap on a row
/// chooses the server: the choice holds at once and is remembered. A server
/// the user added has an info button, which opens its page. Below the list,
/// the chosen server's notice says who sees the user's IP address (spec 2).
///
/// It has no navigation stack of its own: it pushes the page that adds or
/// edits a server in the stack that holds it.
struct ServerList: View {
    /// A server that was added appears in the list as its page closes.
    @Query(sort: \StoredServer.added, animation: .smooth) private var servers: [StoredServer]
    @AppStorage(StoredServer.chosenKey) private var chosenID = ""
    /// The page pushed above the list, while one is.
    @State private var page: Page?

    /// The list, or with `addingServer`, the list with the page that adds a
    /// server already above it.
    init(addingServer: Bool = false) {
        _page = State(initialValue: addingServer ? .newServer : nil)
    }

    var body: some View {
        // The rule of `ChosenServer`: a chosen server that was removed leaves
        // Apple's servers chosen.
        let chosen = servers.first { $0.id.uuidString == chosenID }
        Form {
            Section {
                ServerRow(server: .apple, isChosen: chosen == nil) {
                    choose(nil)
                }
                ForEach(servers) { stored in
                    ServerRow(server: stored.server, isChosen: stored == chosen) {
                        choose(stored)
                    } open: {
                        page = .server(stored)
                    }
                }
                Button {
                    page = .newServer
                } label: {
                    HStack(spacing: ServerRow.spacing) {
                        Checkmark(isShown: false)
                        Text(ServerEditor.addServer)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                #if os(macOS)
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                #endif
            } footer: {
                Text((chosen?.server ?? .apple).privacyNotice)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text(Self.title))
        .toolbarTitleDisplayMode(.inline)
        .navigationDestination(item: $page) { page in
            switch page {
            case .newServer: ServerEditor()
            case .server(let stored): ServerEditor(editing: stored)
            }
        }
    }

    /// Chooses a server, or Apple's servers for nil. The checkmark and the
    /// notice change together, with a short fade.
    private func choose(_ stored: StoredServer?) {
        withAnimation(.easeInOut(duration: 0.2)) {
            chosenID = stored?.id.uuidString ?? ""
        }
    }
}

extension ServerList {
    static let title = LocalizedStringResource("Servers", comment: "The title of the list of servers, in which the user chooses the server to test against, and adds, edits and removes servers: in the sheet that the Test screen's status line opens, and as a page of Settings on iPhone and iPad. Also the label of the row in Settings that leads to it.")

    /// A page that the list pushes above it.
    enum Page: Hashable {
        /// The page that adds a server.
        case newServer
        /// The page of a server the user added, which edits or removes it.
        case server(StoredServer)
    }
}

/// The Servers sheet: the list of servers in a sheet, with Done. Any view
/// opens it, in a sheet of its own.
struct ServersSheet: View {
    let opening: Opening
    @Environment(\.dismiss) private var dismiss

    init(opening: Opening = .list) {
        self.opening = opening
    }

    var body: some View {
        NavigationStack {
            ServerList(addingServer: opening == .newServer)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(role: .confirm) {
                            dismiss()
                        }
                    }
                }
        }
        // The sheet is read: it follows the text size up to the third
        // accessibility size (spec 3.6).
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        #if os(macOS)
        // A sheet on the Mac takes the size of its content, and a form has
        // none of its own. Beside a small window it stands out at the sides.
        .frame(minWidth: 380, idealWidth: 420, minHeight: 360, idealHeight: 480)
        #endif
    }

    /// Where the sheet opens: on the list, or on the page that adds a server,
    /// above the list. After a failed test with no other server to choose,
    /// the Test screen opens it to add one.
    enum Opening: Identifiable {
        case list
        case newServer

        var id: Self { self }
    }
}

/// A server in the list of servers: a checkmark when it is the chosen one, its
/// short name, and below it its kind, with the mark of a server whose
/// certificate is not checked. A tap chooses it. A server the user added has
/// an info button, which opens its page.
private struct ServerRow: View {
    let server: Server
    let isChosen: Bool
    let choose: () -> Void
    var open: (() -> Void)?

    /// The space between the checkmark and the server's name.
    static let spacing: CGFloat = 12

    var body: some View {
        HStack(spacing: Self.spacing) {
            Button(action: choose) {
                HStack(spacing: Self.spacing) {
                    Checkmark(isShown: isChosen)
                    // The colours of text, not of the button's tint: the row
                    // reads as a row of the list.
                    VStack(alignment: .leading, spacing: 2) {
                        Text(server.shortName)
                            .foregroundStyle(Color.primary)
                        details
                            .font(.subheadline)
                            .foregroundStyle(Color.secondary)
                    }
                }
                // The whole width of the row chooses, not its text alone.
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            #if os(macOS)
            .buttonStyle(.plain)
            #endif
            // VoiceOver says of the row its name, its kind and whether it is
            // chosen.
            .accessibilityAddTraits(isChosen ? .isSelected : [])

            if let open {
                Button(action: open) {
                    Image(systemName: "info.circle")
                }
                // Apart from the row: a tap on it opens the server and does
                // not choose it.
                .buttonStyle(.borderless)
                // VoiceOver says which server it edits.
                .accessibilityLabel(Text(ServerEditor.editServer))
                .accessibilityValue(Text(server.shortName))
            }
        }
    }

    /// The server's kind, and for a server whose certificate is not checked,
    /// that it is not.
    private var details: Text {
        guard server.skipsCertificateCheck else { return Text(server.kindName) }
        return Text("\(Text(server.kindName)) · Certificate not checked", comment: "The second line of a server in the list of servers, when the user chose to use the server without checking its certificate: the server's kind, such as LibreSpeed, then this mark.")
    }
}

/// The checkmark of the chosen server. Every row keeps its place, so that the
/// names line up.
private struct Checkmark: View {
    let isShown: Bool

    var body: some View {
        Image(systemName: "checkmark")
            .fontWeight(.semibold)
            .foregroundStyle(.tint)
            .opacity(isShown ? 1 : 0)
            .accessibilityHidden(true)
    }
}

#Preview {
    let store = try! ModelContainer(for: StoredServer.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    store.mainContext.insert(StoredServer(Server(.libreSpeed(address: URL(string: "http://nas.local:8989/")!))))
    store.mainContext.insert(StoredServer(Server(.appleFormat(settings: URL(string: "https://192.168.1.10:4043/.well-known/nq")!), skipsCertificateCheck: true)))
    return Color.clear
        .sheet(isPresented: .constant(true)) {
            ServersSheet()
        }
        .modelContainer(store)
}
