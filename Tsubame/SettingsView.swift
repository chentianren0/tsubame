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
        #if os(macOS)
        // The Settings window takes the size of its content, and a form has
        // none of its own. Like other Settings windows it keeps one width,
        // which also keeps the privacy policy's lines short enough to read.
        .frame(width: 500)
        .frame(minHeight: 360, idealHeight: 460)
        #endif
    }
}

#Preview {
    SettingsView()
}
