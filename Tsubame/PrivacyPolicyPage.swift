import SwiftUI

/// The page of the privacy policy (spec 3.7): the document's title as the
/// page's title, then its headings and paragraphs, as text the user can
/// select and copy.
///
/// It is one page, shown three ways: pushed from About on iPhone and iPad,
/// in a window of its own on the Mac, and in a sheet from the welcome. So it
/// brings no navigation of its own: whoever shows it gives it its bar.
struct PrivacyPolicyPage: View {
    /// The way to the page, in the app's language, wherever a control opens
    /// it. The page itself shows the document in English (`PrivacyPolicy`).
    static let name = LocalizedStringResource("Privacy Policy", comment: "Opens the privacy policy: a row in About on iPhone and iPad, a link on the welcome, and on the Mac a button in the About window and an item in the Help menu. The policy itself is shown in English.")

    #if os(macOS)
    static let windowID = "privacy"
    #endif

    // The document does not change while the app runs, so it is read once.
    private static let policy = try? PrivacyPolicy.bundled()

    /// The width of a column of text that the eye can follow from one line
    /// to the next, which grows with the text: in a wide window the lines
    /// stay short.
    @ScaledMetric(relativeTo: .body) private var readableWidth = 600
    /// The space between paragraphs, which grows with the text.
    @ScaledMetric(relativeTo: .body) private var gap = 12

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: gap) {
                ForEach(Self.policy?.blocks ?? []) { block in
                    switch block.kind {
                    case .heading:
                        Text(block.text)
                            .font(.title3.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, gap)
                    case .paragraph:
                        Text(block.text)
                    }
                }
            }
            .textSelection(.enabled)
            // Under the title, at the system's margin of the scene.
            .frame(maxWidth: readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .scenePadding()
        }
        .navigationTitle(Self.policy?.title ?? "")
    }
}

/// The page in a sheet of its own, over the welcome: with the bar that the
/// page does not bring, and a button that closes the sheet and returns to
/// the welcome.
struct PrivacyPolicySheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PrivacyPolicyPage()
                .toolbar {
                    Button(role: .close) {
                        dismiss()
                    }
                }
        }
        #if os(macOS)
        // The page holds nothing to lose, so the Mac quits with it open.
        .presentationPreventsAppTermination(false)
        #endif
    }
}

#Preview("Pushed") {
    NavigationStack {
        PrivacyPolicyPage()
    }
}

#Preview("In a sheet") {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            PrivacyPolicySheet()
        }
}
