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
        // On the Mac: one main window, and the Test menu.
        Window(Text("Tsubame", comment: "The app's name: on the Mac, the title of its main window."), id: "main") {
            ContentView()
                .environment(runner)
                .frame(minWidth: 340, minHeight: 480)
        }
        .defaultSize(width: 440, height: 720)
        .windowResizability(.contentMinSize)
        .commands {
            TestCommands()
        }
        .modelContainer(store)
        #else
        WindowGroup {
            ContentView()
                .environment(runner)
        }
        .modelContainer(store)
        // An app in the background is soon suspended, and a test that runs
        // on then measures the pause, so it stops, as with Stop.
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                runner.stop()
            }
        }
        #endif
    }
}
