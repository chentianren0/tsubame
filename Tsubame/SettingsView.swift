import SwiftUI

/// The Settings screen: a tab on iPhone and iPad, and its own window on the
/// Mac. Each setting goes into a section of the form, above About.
struct SettingsView: View {
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        AboutView()
                    } label: {
                        Text("About", comment: "An item in Settings and the title of the page it opens, which shows the app's version, source code, licence and privacy policy.")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Settings")
        }
    }
}

#Preview {
    SettingsView()
}
