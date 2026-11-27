import SwiftUI

/// The privacy policy, from the About page and the welcome screen. It shows
/// the document in the repository, title and all.
struct PrivacyView: View {
    // The interface language does not change while the app runs, so the
    // document is read once.
    private static let policy = try? PrivacyPolicy.inInterfaceLanguage()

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
