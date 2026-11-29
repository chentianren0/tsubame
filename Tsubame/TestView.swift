import SwiftData
import SwiftUI
import TsubameEngine

/// The Test screen. It holds the server picker, with the chosen server's
/// privacy notice; the test itself is still to be built around them.
struct TestView: View {
    @Query(sort: \StoredServer.added) private var servers: [StoredServer]
    /// The `id` of the chosen server, or empty for Apple's servers, the
    /// default. It is a user default, so that the choice is remembered.
    @AppStorage("chosenServer") private var chosenServerID = ""
    @State private var isManagingServers = false

    var body: some View {
        NavigationStack {
            VStack {
                Spacer()
                ServerPicker(servers: servers, choice: choice, server: server) {
                    isManagingServers = true
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .navigationTitle("Test")
            .navigationDestination(isPresented: $isManagingServers) {
                ServerList()
            }
        }
    }

    /// The chosen server among those the user added, or nil for Apple's
    /// servers. A chosen server that was removed leaves Apple's servers
    /// chosen.
    private var chosen: StoredServer? {
        servers.first { $0.id.uuidString == chosenServerID }
    }

    /// The server to test against.
    private var server: Server {
        chosen?.server ?? .apple
    }

    private var choice: Binding<UUID?> {
        Binding {
            chosen?.id
        } set: {
            chosenServerID = $0?.uuidString ?? ""
        }
    }
}

/// The server picker, with the chosen server's privacy notice below it, so
/// that the user knows who will see their IP address before testing (spec 2
/// and 3.6). Its menu also leads to the list of servers.
private struct ServerPicker: View {
    let servers: [StoredServer]
    /// The chosen server's `id`, or nil for Apple's servers.
    @Binding var choice: UUID?
    /// The chosen server.
    let server: Server
    let manage: () -> Void

    init(servers: [StoredServer], choice: Binding<UUID?>, server: Server, manage: @escaping () -> Void) {
        self.servers = servers
        _choice = choice
        self.server = server
        self.manage = manage
    }

    var body: some View {
        VStack(spacing: 12) {
            Menu {
                // Toggles, not a picker: a menu shows a toggle's two texts as
                // a title and a subtitle, and a picker's option as one line.
                Section {
                    option(.apple, id: nil)
                    ForEach(servers) { stored in
                        option(stored.server, id: stored.id)
                    }
                }

                Button {
                    manage()
                } label: {
                    Label {
                        Text("Manage Servers…", comment: "An item in the server picker on the Test screen that opens the list of servers, where the user adds, edits and removes servers.")
                    } icon: {
                        Image(systemName: "server.rack")
                    }
                }
            } label: {
                Label {
                    // One line, shortened in the middle, where a host's
                    // name is least telling; the menu shows it whole.
                    Text(server.shortName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } icon: {
                    Image(systemName: "server.rack")
                }
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(Text("Server", comment: "The server picker on the Test screen: the server to test against."))
            .accessibilityValue(Text(server.shortName))

            Text(server.privacyNotice)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)
        }
    }

    /// A server in the picker, checked when it is the chosen one: its short
    /// name, and below it its kind.
    private func option(_ server: Server, id: UUID?) -> some View {
        Toggle(isOn: Binding {
            choice == id
        } set: { isOn in
            if isOn {
                choice = id
            }
        }) {
            Text(server.shortName)
            Text(server.kindName)
        }
    }
}
