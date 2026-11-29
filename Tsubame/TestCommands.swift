#if os(macOS)
import SwiftUI

/// The Mac's Test menu, with the keys of Apple's apps that run something:
/// Start (⌘R) acts on the Test screen while it is shown, so that the chosen
/// server's privacy notice is in view when a test starts. Stop (⌘.) acts
/// while a test runs, wherever the user is: the test goes on while they look
/// at History.
struct TestCommands: Commands {
    @FocusedValue(\.startTest) private var start
    @FocusedValue(\.stopTest) private var stop

    var body: some Commands {
        CommandMenu("Test") {
            Button {
                start?.perform()
            } label: {
                Text("Start", comment: "Starts a speed test: the button on the Test screen, and on the Mac an item in the Test menu.")
            }
            .keyboardShortcut("r")
            .disabled(start == nil)

            Button {
                stop?.perform()
            } label: {
                Text("Stop", comment: "Stops the running speed test: the button on the Test screen, and on the Mac an item in the Test menu.")
            }
            .keyboardShortcut(".")
            .disabled(stop == nil)
        }
    }
}

/// What an item of the Test menu does, offered by the view it acts on.
struct TestMenuAction {
    let perform: () -> Void
}

extension FocusedValues {
    /// Starts a test, while the Test screen is shown and no test runs.
    @Entry var startTest: TestMenuAction?
    /// Stops the running test.
    @Entry var stopTest: TestMenuAction?
}
#endif
