import SwiftUI

@main
struct TsubameApp: App {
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
                .frame(minWidth: 450, minHeight: 300)
        }
        #else
        WindowGroup {
            ContentView()
        }
        #endif
    }
}
