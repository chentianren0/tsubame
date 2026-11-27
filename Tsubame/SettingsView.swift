import SwiftUI

/// The Settings screen: a tab on iPhone and iPad, and its own window on the
/// Mac. A placeholder until there are settings to show.
struct SettingsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Settings", systemImage: "gear")
                .navigationTitle("Settings")
        }
    }
}
