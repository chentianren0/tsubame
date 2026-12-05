import SwiftUI
import TsubameEngine

/// A failed test kept in History (issue 90): what the Test screen said when
/// it failed, why and what the user can do, then what the test was: the
/// server, the connection and how long it ran.
///
/// It is laid out as a result's page is, in the same column and under the
/// same title, but it has no number, so no evidence beside it: where the
/// window is wide it stands alone beside History's list, and where it is
/// narrow it opens out of the test's row as the same card as a result's page
/// (`ResultCard`), with `FailureSections` in it. The words are those of the
/// Test screen, worked out again from the reason and the test's own copy of
/// the server, so that they are what the user read then, also after the
/// server was edited or removed.
struct FailurePage: View {
    let failure: StoredFailure

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                #if os(macOS)
                PageTitle(date: failure.date, subtitle: .testSubtitle(failure.server, failure.connection))
                    .padding(.bottom, PageTitle.gap)
                #endif
                FailureSections(failure: failure)
            }
            .pageColumn()
        }
        .navigationTitle(Text(failure.date.testTitle))
        .navigationSubtitle(Text.testSubtitle(failure.server, failure.connection))
        #if !os(macOS)
        .toolbarTitleDisplayMode(.inline)
        #endif
        // The page is read: it follows the text size up to the third
        // accessibility size, as a result's page does.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }
}

/// What a failed test's page shows: why the test failed, after the symbol of
/// a failed test, as in its row in History, and below it, at the page's full
/// width, what the user can check or do, as the Test screen said it; then
/// what the test was.
struct FailureSections: View {
    let failure: StoredFailure

    var body: some View {
        VStack(alignment: .leading, spacing: ResultPage.sectionGap) {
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
            // The engine gives the data used only with a result.
            TestFacts(server: failure.server, connection: failure.connection, duration: failure.duration, dataUsed: nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
