import SwiftUI

/// The Settings screen: a tab on iPhone and iPad, and its own window on the
/// Mac. On iPhone and iPad it holds About, below the settings to come. On the
/// Mac, where About is a window of its own, it is a placeholder until the
/// first setting.
struct SettingsView: View {
    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Settings")
        }
    }

    @ViewBuilder private var content: some View {
        #if os(macOS)
        ContentUnavailableView("Settings", systemImage: "gear")
            // The placeholder has no size of its own, so this gives the
            // window room for it. It goes with the placeholder.
            .frame(minWidth: 450, minHeight: 300)
        #else
        Form {
            Section {
                NavigationLink {
                    AboutView()
                } label: {
                    Text("About", comment: "On iPhone and iPad: an item in Settings and the title of the page it opens, which shows the app's version, source code, licence and privacy policy.")
                }
            }
        }
        #endif
    }
}

#Preview {
    SettingsView()
}
