import SwiftUI

@main
struct TsubameApp: App {
    init() {
        #if DEBUG
        // Interface tests pass this argument to start as on a first launch.
        if ProcessInfo.processInfo.arguments.contains("-resetWelcome") {
            UserDefaults.standard.removeObject(forKey: WelcomeView.seenKey)
        }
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

        Settings {
            SettingsView()
        }
        #else
        WindowGroup {
            ContentView()
        }
        #endif
    }
}
