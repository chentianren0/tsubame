import SwiftUI

/// About the app: its version, the address of its source code, its licence and
/// its privacy policy. On iPhone and iPad it is a page in Settings. On the Mac
/// it is the app's About window, opened from the app menu, as in Apple's apps.
struct AboutView: View {
    #if os(macOS)
    static let windowID = "about"

    @Environment(\.openWindow) private var openWindow
    #endif

    var body: some View {
        #if os(macOS)
        VStack(spacing: 6) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            Text("Tsubame", comment: "The app's name: on the Mac, the title of its main window and the name in its About window.")
                .font(.title3.bold())
            Group {
                Text("Version \(Self.version) (\(Self.build))", comment: "In the Mac's About window: the app's version, then its build number in parentheses, for example Version 1.0 (1).")
                licence
            }
            .foregroundStyle(.secondary)
            sourceAddress
            Button {
                openWindow(id: PrivacyView.windowID)
            } label: {
                privacyPolicy
            }
            .buttonStyle(.link)
        }
        .font(.callout)
        .multilineTextAlignment(.center)
        .padding([.horizontal, .bottom], 32)
        .frame(minWidth: 300)
        #else
        Form {
            Section {
                LabeledContent {
                    Text("\(Self.version) (\(Self.build))", comment: "On the About page: the app's version, then its build number in parentheses, for example 1.0 (1).")
                } label: {
                    Text("Version", comment: "On the About page: the label of the app's version.")
                }
            }
            Section {
                LabeledContent {
                    sourceAddress
                } label: {
                    Text("Source Code", comment: "On the About page: the label of the address of the app's source code.")
                }
                LabeledContent {
                    licence
                } label: {
                    Text("Licence", comment: "On the About page: the label of the app's licence.")
                }
                NavigationLink {
                    PrivacyView()
                } label: {
                    privacyPolicy
                }
            }
        }
        .navigationTitle(Text("About", comment: "On iPhone and iPad: an item in Settings and the title of the page it opens, which shows the app's version, source code, licence and privacy policy."))
        #endif
    }

    /// The address of the source code, as text the user can copy: the app opens
    /// nothing outside itself.
    private var sourceAddress: some View {
        Text(verbatim: "github.com/chentianren0/tsubame")
            .textSelection(.enabled)
    }

    private var licence: Text {
        Text("GNU GPL 3.0 or later", comment: "On the About page and in the Mac's About window: the name of the app's licence, the GNU General Public License, version 3 or any later version.")
    }

    private var privacyPolicy: Text {
        Text("Privacy Policy", comment: "The privacy policy: a link that opens it on the welcome screen and the About page, and on the Mac the title of its window.")
    }

    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    private static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
}

#if os(macOS)
/// The app menu's About item, which opens the app's About window in place of
/// the system's About panel.
struct AboutCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button {
                openWindow(id: AboutView.windowID)
            } label: {
                Text("About Tsubame", comment: "On the Mac: the item in the app menu that opens the About window, and the title of that window. Tsubame is the app's name.")
            }
        }
    }
}
#endif

#Preview {
    NavigationStack {
        AboutView()
    }
}
