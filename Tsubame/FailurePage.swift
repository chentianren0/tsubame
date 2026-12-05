import SwiftUI
import TsubameEngine

/// A failed test kept in History (issue 90): what the Test screen said when
/// it failed, why and what the user can do, then what the test was: the
/// server, the connection and how long it ran.
///
/// It is laid out as a result's page is, in the same column and under the
/// same title, but it has no number, so no evidence beside it: where the
/// window is wide it stands alone beside History's list. The words are those
/// of the Test screen, worked out again from the reason and the test's own
/// copy of the server, so that they are what the user read then, also after
/// the server was edited or removed.
struct FailurePage: View {
    let failure: StoredFailure

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ResultPage.sectionGap) {
                #if os(macOS)
                PageTitle(date: failure.date, subtitle: subtitle)
                #endif
                reason
                // The engine gives the data used only with a result.
                TestFacts(server: failure.server, connection: failure.connection, duration: failure.duration, dataUsed: nil)
            }
            .padding(.horizontal, Column.margin)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .frame(maxWidth: Column.width + 2 * Column.margin, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(Text(failure.date.testTitle))
        .navigationSubtitle(subtitle)
        #if !os(macOS)
        .toolbarTitleDisplayMode(.inline)
        #endif
        // The page is read: it follows the text size up to the third
        // accessibility size (spec 3.6).
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    /// Why the test failed, after the symbol of a failed test, as in its row
    /// in History, and below it, at the page's full width, what the user can
    /// check or do: as the Test screen said it.
    private var reason: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: FailureGlance.symbol)
                    .foregroundStyle(.secondary)
                Text(failure.reason.title(for: failure.server))
                    .fontWeight(.semibold)
            }
            .font(.title3)
            Text(failure.reason.message(for: failure.server))
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// The server and the kind of connection, below the title.
    private var subtitle: Text {
        .testSubtitle(failure.server, failure.connection)
    }
}
