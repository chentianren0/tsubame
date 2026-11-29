import SwiftData
import SwiftUI
import TsubameEngine

/// The Test screen (spec 3.1 and 3.4): what the test shows, then Start or
/// Stop, and the server picker with the chosen server's privacy notice, so
/// that the user knows who will see their IP address before testing.
///
/// The test itself belongs to the app's `TestRunner`. The screen asks it to
/// start, after asking the user when the connection is mobile data, and shows
/// its state: readings while it runs, then the result, or why it failed.
struct TestView: View {
    @Environment(TestRunner.self) private var runner
    @Query(sort: \StoredServer.added) private var servers: [StoredServer]
    /// The `id` of the chosen server, or empty for Apple's servers, the
    /// default. It is a user default, so that the choice is remembered.
    @AppStorage("chosenServer") private var chosenServerID = ""
    @AppStorage(MobileData.asksKey) private var asksOnMobileData = true
    @State private var isManagingServers = false
    @State private var isAddingServer = false
    @State private var isAskingAboutMobileData = false

    var body: some View {
        @Bindable var runner = runner
        NavigationStack {
            TestLayout {
                TestDisplay(state: runner.state, choices: choices, choose: choose) {
                    isAddingServer = true
                }
            } controls: {
                controls
            }
            #if os(macOS)
            // The Test menu's Start acts on this screen while it is shown, so
            // that the chosen server's privacy notice is in view.
            .focusedSceneValue(\.startTest, runner.isRunning ? nil : TestMenuAction(perform: start))
            #endif
            .navigationTitle("Test")
            .navigationDestination(isPresented: $isManagingServers) {
                ServerList()
            }
        }
        .alert(
            Text("Test on Mobile Data?", comment: "The title of the question before a test on mobile data, which includes an iPhone's Personal Hotspot. Its buttons are Cancel and Run."),
            isPresented: $isAskingAboutMobileData
        ) {
            Button(role: .cancel) {}
            Button {
                runner.start(server)
            } label: {
                Text("Run", comment: "The button in the question before a test on mobile data that runs the test.")
            }
        } message: {
            Text(MobileData.dataUse)
        }
        // The title alone: the system's error text is not written for the
        // user. The result is still shown.
        .alert(
            Text("Couldn't Save Result", comment: "The title of the alert shown when the result of a test cannot be saved to History."),
            isPresented: $runner.saveFailed
        ) {}
        .sheet(isPresented: $isAddingServer) {
            ServerEditor()
        }
        // What a failure said was about the server chosen before.
        .onChange(of: chosenServerID) {
            runner.clearFailure()
        }
    }

    /// Start or Stop, and below it the server picker with the chosen server's
    /// privacy notice.
    private var controls: some View {
        VStack(spacing: 20) {
            Button {
                if runner.isRunning {
                    runner.stop()
                } else {
                    start()
                }
            } label: {
                Group {
                    if runner.isRunning {
                        Text("Stop", comment: "Stops the running speed test: the button on the Test screen, and on the Mac an item in the Test menu.")
                    } else {
                        Text("Start", comment: "Starts a speed test: the button on the Test screen, and on the Mac an item in the Test menu.")
                    }
                }
                .frame(minWidth: 120)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            // The server stays as it is while its test runs.
            ServerPicker(servers: servers, choice: choice, server: server) {
                isManagingServers = true
            }
            .disabled(runner.isRunning)
        }
        .padding()
    }

    /// Starts a test against the chosen server, asking first when the
    /// connection is mobile data, unless the user turned the question off in
    /// Settings (spec 3.4).
    private func start() {
        if asksOnMobileData && runner.isOnMobileData {
            isAskingAboutMobileData = true
        } else {
            runner.start(server)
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

    /// Every server the user can choose: Apple's, then those the user added.
    private var choices: [ServerChoice] {
        [ServerChoice(id: nil, server: .apple)] + servers.map { ServerChoice(id: $0.id, server: $0.server) }
    }

    private func choose(_ id: UUID?) {
        chosenServerID = id?.uuidString ?? ""
    }

    private var choice: Binding<UUID?> {
        Binding {
            chosen?.id
        } set: {
            choose($0)
        }
    }
}

/// A server the user can choose: Apple's servers, which have no `id`, or one
/// the user added.
struct ServerChoice: Identifiable {
    let id: UUID?
    let server: Server
}

/// The Test screen's two parts: what the test shows, and the controls that
/// run it. Side by side where the space is wider than tall, the controls
/// trailing; otherwise one above the other, the controls below at the height
/// they need, up to half. Where the screen folds, as an iPhone Duo's does half
/// open, each part keeps to its own side of the fold (issue 26). The controls
/// scroll when their part is too small for them.
///
/// Not an `ArrangementView`: on a closed iPhone Duo held sideways, its split
/// style shows the first view alone, which would hide Start or the readings.
private struct TestLayout<Display: View, Controls: View>: View {
    @ViewBuilder let display: Display
    @ViewBuilder let controls: Controls

    var body: some View {
        GeometryReader { proxy in
            let fold = Self.fold(in: proxy)
            let isSideBySide = fold.map { $0.height > $0.width } ?? (proxy.size.width > proxy.size.height)
            // Each part's length along the split, where a fold sets it.
            let displayLength = fold.map { isSideBySide ? $0.minX : $0.minY }
            let controlsLength = fold.map { isSideBySide ? proxy.size.width - $0.maxX : proxy.size.height - $0.maxY }
            let isBelow = !isSideBySide && fold == nil
            let layout = isSideBySide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))

            layout {
                display
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .frame(width: isSideBySide ? displayLength : nil, height: isSideBySide ? nil : displayLength)
                if let fold {
                    Color.clear
                        .frame(width: isSideBySide ? fold.width : nil, height: isSideBySide ? nil : fold.height)
                }
                controls
                    .scrollingWhenTall()
                    .frame(maxWidth: .infinity, maxHeight: isBelow ? proxy.size.height / 2 : .infinity)
                    .frame(width: isSideBySide ? controlsLength : nil, height: isSideBySide ? nil : controlsLength)
                    // Below the display, the controls take the height they
                    // need, up to half, so that large text leaves the
                    // readings room.
                    .fixedSize(horizontal: false, vertical: isBelow)
            }
        }
    }

    /// Where the screen folds, in the proxy's space, when it does now: an
    /// iPhone Duo half open. Open flat, or on any other device, it does not.
    private static func fold(in proxy: GeometryProxy) -> CGRect? {
        if #available(iOS 27.1, macOS 27.1, *) {
            proxy.reservedRegions(kind: .division).first?.frame
        } else {
            nil
        }
    }
}

extension View {
    /// The view in a scroll view that scrolls only when the view is taller
    /// than its space, and centres it otherwise, so that large text is never
    /// cut off.
    func scrollingWhenTall() -> some View {
        ScrollView {
            frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center, for: .alignment)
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
