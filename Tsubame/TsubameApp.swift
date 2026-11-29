import SwiftData
import SwiftUI

@main
struct TsubameApp: App {
    /// The app's store, on the device only (spec 4): the results and the
    /// servers the user added.
    private let store: ModelContainer
    /// The test the app runs, one at a time for the whole app. It saves its
    /// results to the store.
    @State private var runner: TestRunner

    #if !os(macOS)
    @Environment(\.scenePhase) private var scenePhase
    #endif

    init() {
        do {
            store = try ModelContainer(for: StoredResult.self, StoredServer.self, configurations: ModelConfiguration(cloudKitDatabase: .none))
        } catch {
            fatalError("The app's store could not be opened: \(error)")
        }
        _runner = State(initialValue: TestRunner(store: store.mainContext))
    }

    var body: some Scene {
        #if os(macOS)
        // On the Mac: one main window, Settings in a window of its own, and
        // the About window with the privacy policy's window, which it opens.
        Window(Text("Tsubame", comment: "The app's name: on the Mac, the title of its main window and the name in its About window."), id: "main") {
            ContentView()
                .environment(runner)
        }
        .commands {
            AboutCommands()
            TestCommands()
            HistoryCommands()
        }
        .modelContainer(store)

        Settings {
            SettingsView()
        }

        Window(Text("About Tsubame", comment: "On the Mac: the item in the app menu that opens the About window, and the title of that window. Tsubame is the app's name."), id: AboutView.windowID) {
            AboutView()
                // Like the system's About panel: a close button and no title
                // in the bar, no minimizing, and the size of its content.
                .toolbar(removing: .title)
                .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
                .windowMinimizeBehavior(.disabled)
        }
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)

        Window(Text("Privacy Policy", comment: "The privacy policy: a link that opens it on the welcome screen and the About page, and on the Mac the title of its window."), id: PrivacyView.windowID) {
            PrivacyView()
        }
        // A width that keeps the policy's lines short enough to read.
        .defaultSize(width: 500, height: 600)
        .restorationBehavior(.disabled)
        #else
        WindowGroup {
            ContentView()
                .environment(runner)
        }
        .modelContainer(store)
        // An app in the background is soon suspended, and a test that runs
        // on then measures the pause, so it stops, as with Stop. The app's
        // phase is the background only when all its windows are.
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                runner.stop()
            }
        }
        #endif
    }
}
