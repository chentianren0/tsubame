import SwiftData
import SwiftUI

@main
struct TsubameApp: App {
    /// The app's one store, which every scene shares.
    private let store: ModelContainer

    init() {
        do {
            store = try .app(inMemory: Self.keepsStoreInMemory)
        } catch {
            fatalError("The app's store could not be opened: \(error)")
        }
    }

    /// Whether the store lives in memory only. Interface tests pass this
    /// argument so that they leave the history on the device alone. Debug
    /// builds only.
    private static var keepsStoreInMemory: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-inMemoryStore")
        #else
        false
        #endif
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
        .modelContainer(store)
        #else
        WindowGroup {
            ContentView()
        }
        .modelContainer(store)
        #endif
    }
}
