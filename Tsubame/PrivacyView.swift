import SwiftUI

/// The privacy policy, from the welcome screen and the About page; on the Mac
/// the About window opens it in a window of its own. It shows the document in
/// the repository, title and all, as text the user can select and copy.
struct PrivacyView: View {
    #if os(macOS)
    static let windowID = "privacy"
    #endif

    // The document does not change while the app runs, so it is read once.
    private static let policy = try? PrivacyPolicy.bundled()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Self.policy?.blocks ?? []) { block in
                    switch block.kind {
                    case .heading:
                        Text(block.text)
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, 8)
                    case .paragraph:
                        Text(block.text)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .textSelection(.enabled)
        }
        .navigationTitle(Self.policy?.title ?? "")
    }
}

#Preview {
    NavigationStack {
        PrivacyView()
    }
}
