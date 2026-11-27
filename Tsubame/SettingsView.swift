import SwiftUI

/// The Settings screen: a tab on iPhone and iPad, and its own window on the
/// Mac. A placeholder until there are settings to show.
struct SettingsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Settings", systemImage: "gear")
                .navigationTitle("Settings")
                #if os(macOS)
                // The placeholder has no size of its own, so this gives the
                // Mac's Settings window room for it. It goes with the placeholder.
                .frame(minWidth: 450, minHeight: 300)
                #endif
        }
    }
}
