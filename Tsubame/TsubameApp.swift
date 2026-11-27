import SwiftData
import SwiftUI

@main
struct TsubameApp: App {
    /// The app's store, on the device only (spec 4).
    private let store: ModelContainer

    init() {
        do {
            store = try ModelContainer(for: StoredResult.self, configurations: ModelConfiguration(cloudKitDatabase: .none))
        } catch {
            fatalError("The app's store could not be opened: \(error)")
        }
    }

    var body: some Scene {
        #if os(macOS)
        // On the Mac: one main window, and Settings in a window of its own.
        Window(Text("Tsubame", comment: "The app's name, the title of its main window on the Mac."), id: "main") {
            ContentView()
        }
        .commands {
            TestCommands()
        }
        .modelContainer(store)

        Settings {
            SettingsView()
        }
        #else
        WindowGroup {
            ContentView()
        }
        .modelContainer(store)
        #endif
    }
}
