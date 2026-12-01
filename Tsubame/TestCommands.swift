#if os(macOS)
import SwiftUI
import TsubameEngine

/// The Mac's Test menu, with the keys of Apple's apps that run something:
/// Start (⌘R) and Stop (⌘.).
struct TestCommands: Commands {
    @FocusedValue(\.testMenu) private var menu

    var body: some Commands {
        CommandMenu(Text("Test", comment: "On the Mac, the menu that holds Start and Stop.")) {
            Button {
                menu?.start()
            } label: {
                Text("Start", comment: "Starts a speed test: the button on the Test screen, and on the Mac an item in the Test menu.")
            }
            .keyboardShortcut("r")
            .disabled(menu?.isRunning != false)

            Button {
                menu?.stop()
            } label: {
                Text("Stop", comment: "Stops the running speed test: the button on the Test screen, and on the Mac an item in the Test menu.")
            }
            .keyboardShortcut(".")
            .disabled(menu?.isRunning != true)
        }
    }
}

/// What the Test menu acts on, offered by the Test screen: the app's test,
/// the server that Start tests against, and whether a test is running. It
/// holds no closure, so that the menu is drawn again only when one of the
/// three changes.
struct TestMenu: Equatable {
    let runner: TestRunner
    let server: Server
    let isRunning: Bool

    func start() {
        runner.start(server)
    }

    func stop() {
        runner.stop()
    }

    static func == (a: TestMenu, b: TestMenu) -> Bool {
        a.runner === b.runner && a.server == b.server && a.isRunning == b.isRunning
    }
}

extension FocusedValues {
    /// The Test menu's subject, while the Test screen is shown.
    @Entry var testMenu: TestMenu?
}
#endif
