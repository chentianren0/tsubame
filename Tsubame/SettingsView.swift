import SwiftUI

/// The Settings screen: a tab on iPhone and iPad, and its own window on the
/// Mac. It holds the switch for the question before a test on mobile data,
/// and on iPhone and iPad, About, which on the Mac is a window of its own.
struct SettingsView: View {
    @AppStorage(MobileData.asksKey) private var asksOnMobileData = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $asksOnMobileData) {
                        Text("Ask Before Testing on Mobile Data", comment: "A switch in Settings: whether the app asks before each test on mobile data, which includes an iPhone's Personal Hotspot.")
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(MobileData.dataUse)
                        Text("Mobile data includes a connection through an iPhone's Personal Hotspot.", comment: "Below the switch in Settings that makes the app ask before a test on mobile data: a Mac or an iPad joined to an iPhone's hotspot is on mobile data too.")
                    }
                }

                #if !os(macOS)
                Section {
                    NavigationLink {
                        AboutView()
                    } label: {
                        Text("About", comment: "On iPhone and iPad: an item in Settings and the title of the page it opens, which shows the app's version, source code, licence and privacy policy.")
                    }
                }
                #endif
            }
            .formStyle(.grouped)
            .navigationTitle("Settings")
        }
        #if os(macOS)
        // A window of the width of the Mac's settings windows, and the height
        // of its one setting: a form has no size of its own.
        .frame(width: 450, height: 180)
        #endif
    }
}

/// The question before a test on mobile data (spec 3.4), which appears every
/// time until the user turns it off in Settings.
enum MobileData {
    /// The user default that says whether the app asks. It is on until the
    /// user turns it off.
    static let asksKey = "asksOnMobileData"

    /// How much data a test uses: the question's message, and the start of
    /// the explanation below its switch in Settings.
    static let dataUse = LocalizedStringResource("A test can use hundreds of megabytes, and more than a gigabyte on a very fast line.", comment: "The message of the question before a test on mobile data, and the first sentence below its switch in Settings.")
}

#Preview {
    SettingsView()
}
