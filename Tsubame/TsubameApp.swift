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
                // The window takes the size of its content, and a form has
                // none of its own. Like other Settings windows it keeps one
                // width, which also keeps the privacy policy's lines short
                // enough to read.
                .frame(width: 500)
                .frame(minHeight: 360, idealHeight: 460)
        }
        #else
        WindowGroup {
            ContentView()
        }
        #endif
    }
}
