import SwiftUI

/// The About page in Settings: the version, the source repository, the licence
/// and the privacy policy.
struct AboutView: View {
    private static let repository = URL(string: "https://github.com/chentianren0/tsubame")!
    private static let licence = URL(string: "https://github.com/chentianren0/tsubame/blob/main/LICENSE")!

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    Text("\(Self.version) (\(Self.build))", comment: "On the About page: the app's version, then its build number in parentheses, for example 1.0 (1).")
                } label: {
                    Text("Version", comment: "On the About page: the label of the app's version.")
                }
            }
            Section {
                Link(destination: Self.repository) {
                    Text("Source Code", comment: "On the About page: a link that opens the app's source code on GitHub.")
                }
                Link(destination: Self.licence) {
                    LabeledContent {
                        Text("GNU GPL 3.0 or later", comment: "On the About page: the name of the app's licence, the GNU General Public License, version 3 or any later version.")
                    } label: {
                        Text("Licence", comment: "On the About page: a link that opens the text of the app's licence.")
                    }
                }
                NavigationLink {
                    PrivacyView()
                } label: {
                    Text("Privacy Policy", comment: "A link that opens the privacy policy, on the welcome screen and on the About page.")
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text("About", comment: "An item in Settings and the title of the page it opens, which shows the app's version, source code, licence and privacy policy."))
    }

    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    private static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
}

#Preview {
    NavigationStack {
        AboutView()
    }
}
