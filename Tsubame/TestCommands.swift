#if os(macOS)
import SwiftUI

/// The Mac's Test menu. Start and Stop stay disabled until the Test screen
/// exists to run them.
struct TestCommands: Commands {
    var body: some Commands {
        CommandMenu("Test") {
            Button {
            } label: {
                Text("Start", comment: "An item in the Test menu on the Mac that starts a speed test.")
            }
            .disabled(true)

            Button {
            } label: {
                Text("Stop", comment: "An item in the Test menu on the Mac that stops the running speed test.")
            }
            .disabled(true)
        }
    }
}
#endif
