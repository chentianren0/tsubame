import SwiftUI

/// About the app (spec 3.7): its icon, its name and version, the address of
/// its source code, its licence and the way to the privacy policy. On iPhone
/// and iPad it is the last block of the Settings page. On the Mac it is the
/// app's own About window, which the app menu opens in place of the system's
/// About panel, as in Apple's apps.
enum About {
    /// The app's name.
    static let name = LocalizedStringResource("Tsubame", comment: "The app's name: in About beside its icon, and on the Mac the title of its main window.")

    /// The version with its build number, as the project sets them.
    static var version: LocalizedStringResource {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? ""
        let build = info["CFBundleVersion"] as? String ?? ""
        return LocalizedStringResource("Version \(version) (\(build))", comment: "In About: the app's version, then its build number in parentheses, such as Version 1.1.0 (1).")
    }

    /// Where the source code is, written out: the app opens nothing outside
    /// itself (spec 2), so the user copies the address. VoiceOver reads it
    /// with its dots and slashes, as an address is spelled.
    static let sourceAddress = "github.com/chentianren0/tsubame"

    static let licence = LocalizedStringResource("GNU GPL 3.0 or later", comment: "In About: the app's licence, the GNU General Public License, version 3 or any later version, by its short name.")

    /// The licence in words, for VoiceOver, which would spell out "GPL".
    static let spokenLicence = LocalizedStringResource("GNU General Public License, version 3 or later", comment: "What VoiceOver reads for the app's licence in About, in place of its short name, GNU GPL 3.0 or later.")
}

#if !os(macOS)
/// About on iPhone and iPad: the last block of the Settings page. The app's
/// icon with its name and version, then the source code, the licence and the
/// privacy policy, which is pushed.
struct AboutSection: View {
    var body: some View {
        Section {
            AppIdentity()
            LabeledContent {
                Text(verbatim: About.sourceAddress)
                    .textSelection(.enabled)
                    .speechAlwaysIncludesPunctuation()
            } label: {
                Text("Source Code", comment: "In About on iPhone and iPad: the label of the address of the app's source code.")
            }
            LabeledContent {
                Text(About.licence)
                    .accessibilityLabel(Text(About.spokenLicence))
            } label: {
                Text("Licence", comment: "In About on iPhone and iPad: the label of the app's licence.")
            }
            NavigationLink {
                PrivacyPolicyPage()
            } label: {
                Text(PrivacyPolicyPage.name)
            }
        }
    }
}

/// The app's icon, with its name and version beside it. Where the words do
/// not fit beside the icon, at the largest text sizes on a narrow screen,
/// they go below it, where they have the row's width.
private struct AppIdentity: View {
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                icon
                words
            }
            VStack(alignment: .leading, spacing: 12) {
                icon
                words
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    /// The image of the icon made with Icon Composer, which the system gives
    /// no image of on iPhone and iPad, at the 64 points it is made for.
    private var icon: some View {
        Image(.appIcon)
            .resizable()
            .frame(width: 64, height: 64)
            .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(About.name)
                .font(.title2.weight(.semibold))
            Text(About.version)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
#endif

#if os(macOS)
/// The Mac's About window: the icon, the name and the version, the address
/// of the source code and the licence, and a button that opens the privacy
/// policy in its own window. Like the system's About panel it has no title in
/// its bar, cannot be minimized and takes the size of its content.
struct AboutWindow: View {
    static let id = "about"
    static let title = LocalizedStringResource("About Tsubame", comment: "On the Mac: the item in the app menu that opens the About window, and that window's name in the Window menu. Tsubame is the app's name.")

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            Text(About.name)
                .font(.title3.bold())
                .padding(.top, 10)
            Text(About.version)
                .foregroundStyle(.secondary)
                .padding(.top, 2)
            VStack(spacing: 2) {
                Text(verbatim: About.sourceAddress)
                    .textSelection(.enabled)
                    .speechAlwaysIncludesPunctuation()
                    // Selectable text gives the window too small a width of
                    // its own, which would cut the address short.
                    .fixedSize()
                Text(About.licence)
                    .accessibilityLabel(Text(About.spokenLicence))
            }
            .padding(.top, 12)
            Button {
                openWindow(id: PrivacyPolicyPage.windowID)
            } label: {
                Text(PrivacyPolicyPage.name)
            }
            .padding(.top, 16)
        }
        .font(.callout)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 40)
        .padding(.bottom, 24)
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .windowMinimizeBehavior(.disabled)
    }
}

/// The app menu's About item, which opens the About window in place of the
/// system's panel, and the Help menu, which holds the privacy policy: the app
/// has no help book.
struct AboutCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button {
                openWindow(id: AboutWindow.id)
            } label: {
                Text(AboutWindow.title)
            }
        }
        CommandGroup(replacing: .help) {
            Button {
                openWindow(id: PrivacyPolicyPage.windowID)
            } label: {
                Text(PrivacyPolicyPage.name)
            }
        }
    }
}
#endif

#if os(macOS)
#Preview {
    AboutWindow()
}
#else
#Preview {
    NavigationStack {
        Form {
            AboutSection()
        }
    }
}
#endif
