#if os(macOS)
import SwiftUI
import TsubameEngine

/// The Mac's Test menu, with the keys of Apple's apps that run something:
/// Start (⌘R) and Stop (⌘.). Both work in whichever place the window shows,
/// and Start brings the window back to Test, where the test is shown.
struct TestCommands: Commands {
    @FocusedValue(\.testMenu) private var menu
    @FocusedBinding(\.place) private var place

    var body: some Commands {
        CommandMenu(Text(Place.test.title)) {
            Button {
                place = .test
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

/// What the Test menu acts on, offered by the window: the app's test, the
/// server that Start tests against, and whether a test is running. It holds
/// no closure, so that the menu is drawn again only when one of the three
/// changes.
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
    /// The Test menu's subject, in the focused window.
    @Entry var testMenu: TestMenu?
}

extension View {
    /// Offers the Test menu its subject. The window offers it, not the Test
    /// screen, so that the menu works in every place: a place that is not
    /// shown offers nothing.
    func offersTestMenu() -> some View {
        modifier(TestMenuSubject())
    }
}

private struct TestMenuSubject: ViewModifier {
    @Environment(TestRunner.self) private var runner
    @ChosenServer private var server

    func body(content: Content) -> some View {
        content
            .focusedSceneValue(\.testMenu, TestMenu(runner: runner, server: server, isRunning: runner.isRunning))
    }
}
#endif
