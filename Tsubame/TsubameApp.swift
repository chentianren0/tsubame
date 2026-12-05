import SwiftData
import SwiftUI

@main
struct TsubameApp: App {
    /// The app's store, on the device only (spec 4): the results, the failed
    /// tests and the servers the user added.
    private let store: ModelContainer
    /// The test the app runs, one at a time for the whole app. It saves its
    /// results to the store.
    @State private var runner: TestRunner

    #if !os(macOS)
    @Environment(\.scenePhase) private var scenePhase
    #endif

    init() {
        // The store on the device is a file of the app's own, `Tsubame.store`,
        // in a folder named for the app's bundle identifier in Application
        // Support, where an app keeps the files it needs that the user does
        // not handle; SwiftData makes the folder. Inside the sandbox, on every
        // system, Application Support is in the app's container. Outside it,
        // on the Mac, it is the user's, shared by every program, and
        // SwiftData's default store there, `default.store`, is one file for
        // each program that names none of its own: opening it would migrate
        // it to the app's models and drop the other programs' tables.
        let file = URL.applicationSupportDirectory
            .appending(components: Bundle.main.bundleIdentifier!, "Tsubame.store")
        // The debug build can open a store of its own in memory instead
        // (`SampleStore`).
        #if DEBUG
        let sampleStore = SampleStore.chosen
        let inMemory = sampleStore != nil
        #else
        let inMemory = false
        #endif
        do {
            let configuration = inMemory
                ? ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
                : ModelConfiguration(url: file, cloudKitDatabase: .none)
            store = try ModelContainer(for: .app, configurations: configuration)
            #if DEBUG
            if sampleStore == .samples {
                try store.mainContext.keepSampleResults()
            }
            #endif
        } catch {
            fatalError("The app's store could not be opened: \(error)")
        }
        _runner = State(initialValue: TestRunner(store: store.mainContext))
    }

    var body: some Scene {
        #if os(macOS)
        // On the Mac: one main window, its places in the View menu, the Test
        // menu, and the results' items in the File and Edit menus; Settings,
        // About and the privacy policy in windows of their own.
        Window(Text(About.name), id: "main") {
            Places()
                .environment(runner)
                // Wider while a result's evidence stands beside its page, and
                // while History shows its results.
                .windowWidth(atLeast: 340)
                .frame(minHeight: 480)
        }
        .defaultSize(width: 440, height: 720)
        .windowResizability(.contentMinSize)
        .commands {
            AboutCommands()
            PlaceCommands()
            TestCommands()
            ResultsCommands()
            // Show and Hide Inspector in the View menu, for a result's
            // evidence.
            InspectorCommands()
        }
        .modelContainer(store)

        Settings {
            SettingsScreen()
        }

        // The About window and the policy's open from the app menu and the
        // Help menu, not from the Window menu, where SwiftUI would list them.
        Window(Text(AboutWindow.title), id: AboutWindow.id) {
            AboutWindow()
        }
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Window(Text(PrivacyPolicyPage.name), id: PrivacyPolicyPage.windowID) {
            PrivacyPolicyPage()
                .frame(minWidth: 360, minHeight: 300)
        }
        // A width that keeps the policy's lines short enough to read.
        .defaultSize(width: 520, height: 640)
        .windowResizability(.contentMinSize)
        .restorationBehavior(.disabled)
        .commandsRemoved()
        #else
        WindowGroup {
            Places()
                .environment(runner)
                // A window is never shorter than the Test screen needs above
                // the tab bar at the largest standard text size. The smallest
                // window of an iPad is shorter, and every iPhone is taller.
                .frame(minHeight: 560)
        }
        .windowResizability(.contentMinSize)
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

extension Schema {
    /// The models of the app's store: the results with what they measured,
    /// the failed tests, and the servers the user added.
    static var app: Schema {
        Schema([StoredResult.self, StoredFailure.self, StoredServer.self])
    }
}
