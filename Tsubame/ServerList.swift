import SwiftData
import SwiftUI
import TsubameEngine

/// "Manage servers": the servers the user added, from the Test screen's
/// server picker (spec 3.6). From here the user adds a server, edits one, and
/// removes one. Apple's servers are built in, so they are not listed.
struct ServerList: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \StoredServer.added) private var servers: [StoredServer]

    @State private var isAdding = false
    @State private var editing: StoredServer?
    @State private var deleteFailed = false

    var body: some View {
        List {
            ForEach(servers) { stored in
                Button {
                    editing = stored
                } label: {
                    ServerListRow(server: stored.server)
                }
                // The row reads as a row of the list, not as a button: on
                // the Mac the default style draws a bordered button.
                .foregroundStyle(.primary)
                #if os(macOS)
                .buttonStyle(.plain)
                #endif
                .contextMenu {
                    Button {
                        editing = stored
                    } label: {
                        Label {
                            Text("Edit…", comment: "An item in the menu of a server in the list of servers that opens the sheet to edit it.")
                        } icon: {
                            Image(systemName: "pencil")
                        }
                    }
                    Button(role: .destructive) {
                        delete([stored])
                    } label: {
                        Label {
                            Text("Delete", comment: "An item in the menu of a server in the list of servers that removes the server.")
                        } icon: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
            .onDelete { offsets in
                delete(offsets.map { servers[$0] })
            }
        }
        .overlay {
            if servers.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("No Servers", comment: "The title of the list of servers when the user has added none.")
                    } icon: {
                        Image(systemName: "server.rack")
                    }
                } description: {
                    Text("Add your own server, or a LibreSpeed or OpenSpeedTest server, to test against it.", comment: "The description of the list of servers when the user has added none.")
                } actions: {
                    Button {
                        isAdding = true
                    } label: {
                        Text("Add Server", comment: "The button in the empty list of servers that opens the sheet to add a server.")
                    }
                }
            }
        }
        .navigationTitle(Text("Servers", comment: "The title of the list of the servers the user added, which the item Manage Servers opens."))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isAdding = true
                } label: {
                    Label {
                        Text("Add Server", comment: "The button in the list of servers that opens the sheet to add a server.")
                    } icon: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .sheet(isPresented: $isAdding) {
            ServerEditor()
        }
        .sheet(item: $editing) { stored in
            ServerEditor(editing: stored)
        }
        .alert(
            Text("Couldn't Delete Server", comment: "The title of the alert shown when a server in the list of servers cannot be removed."),
            isPresented: $deleteFailed
        ) {}
    }

    /// Removes servers. If the removal cannot be saved, it is discarded, so
    /// that the list stays what the store holds. A result keeps its own copy
    /// of its server, so History does not change (spec 3.5).
    private func delete(_ servers: [StoredServer]) {
        for server in servers {
            modelContext.delete(server)
        }
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            deleteFailed = true
        }
    }
}

/// A server in the list of servers: its short name, and below it its kind.
private struct ServerListRow: View {
    let server: Server

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(server.shortName)
            Text(server.kindName)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        // The whole width of the row opens the server, not its text alone.
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}
