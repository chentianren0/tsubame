#if os(macOS)
import SwiftUI

/// History's commands in the Mac's menu bar, which holds every command of the
/// app: File › Export Results… and Edit › Delete All Results…. They act on
/// History's list while it is shown, and are dimmed elsewhere, a result's page
/// included.
struct HistoryCommands: Commands {
    @FocusedValue(\.history) private var history

    var body: some Commands {
        CommandGroup(after: .importExport) {
            Button {
                history?.export()
            } label: {
                Text("Export Results…", comment: "An item in the File menu on the Mac that exports every result in History as a JSON file.")
            }
            .disabled(history?.hasResults != true)
        }
        CommandGroup(after: .pasteboard) {
            Button {
                history?.deleteAll()
            } label: {
                Text("Delete All Results…", comment: "An item in the Edit menu on the Mac that deletes every result in History, after a confirmation.")
            }
            .disabled(history?.hasResults != true)
        }
    }
}

/// What History offers the menu bar while it is shown.
struct HistoryCommandActions {
    var hasResults: Bool
    var export: () -> Void
    var deleteAll: () -> Void
}

extension FocusedValues {
    @Entry var history: HistoryCommandActions?
}
#endif
