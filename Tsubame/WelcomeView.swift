import SwiftUI

/// The welcome screen of the first launch: what the app does, who sees the
/// user's IP address, and a link to the privacy policy. It counts as seen once
/// it is closed, with Continue or in any other way the system offers.
struct WelcomeView: View {
    /// The key in user defaults that records that the welcome screen was seen.
    /// Interface tests start past the welcome screen with the launch arguments
    /// `-welcomeSeen YES`.
    static let seenKey = "welcomeSeen"

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Text("Welcome to Tsubame", comment: "The title of the welcome screen shown on the first launch. Tsubame is the app's name.")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("Tsubame measures the download and upload speed, latency and responsiveness of your network connection.", comment: "On the welcome screen, under the title: what the app does.")
                    VStack(spacing: 8) {
                        Text("The server you test against sees your IP address.", comment: "On the welcome screen: the one sentence on privacy, above the link to the privacy policy.")
                        NavigationLink {
                            PrivacyView()
                        } label: {
                            Text("Privacy Policy", comment: "A link that opens the privacy policy, on the welcome screen and on the About page.")
                        }
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding()
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    dismiss()
                } label: {
                    Text("Continue", comment: "The button that closes the welcome screen.")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .padding()
            }
        }
        #if os(macOS)
        // A sheet on the Mac takes the size of its content, and a scroll view
        // has none of its own.
        .frame(minWidth: 420, minHeight: 360)
        #endif
    }
}

#Preview {
    WelcomeView()
}
