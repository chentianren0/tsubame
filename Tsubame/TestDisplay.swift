import SwiftUI
import TsubameEngine

/// What the Test screen shows of the test: an invitation before the first
/// one, the readings while one runs, its result once it ends, or why it
/// failed. A stopped test leaves nothing to show.
struct TestDisplay: View {
    let state: TestRunner.State
    /// Every server the user can choose, from which a failure offers the
    /// others.
    let choices: [ServerChoice]
    let choose: (UUID?) -> Void
    let addServer: () -> Void

    var body: some View {
        switch state {
        case .ready:
            ContentUnavailableView {
                Label {
                    Text("Test Your Connection", comment: "On the Test screen before a test, above Start: what the screen is for.")
                } icon: {
                    Image(systemName: "gauge.with.needle")
                }
            }
            .scrollingWhenTall()
        case .running:
            LiveReadingsForm()
        case .finished(let result, let connection):
            // As its page in History shows it.
            ResultForm(result: result, connection: connection)
        case .failed(let failure, let server):
            FailureView(
                failure: failure,
                server: server,
                others: choices.filter { $0.server != server },
                choose: choose,
                addServer: addServer
            )
            .scrollingWhenTall()
        }
    }
}

/// The readings of a running test, under the headings of a result's page and
/// in its order: each main number's latest reading, the speed of each
/// direction large. A group appears with its first reading, and the group
/// being measured ends with a spinner, so that the user sees where the test
/// is. No section is ever empty: an empty one runs its heading into the next
/// on the Mac.
private struct LiveReadingsForm: View {
    @Environment(TestRunner.self) private var runner

    var body: some View {
        let live = runner.live
        Form {
            ForEach(MetricGroup.allCases, id: \.self) { group in
                let metrics = group.metrics.filter { live.latest[$0] != nil }
                if !metrics.isEmpty || group == live.group {
                    Section {
                        ForEach(metrics, id: \.self) { metric in
                            MetricValueRow(metric: metric, value: live.latest[metric])
                        }
                        if group == live.group {
                            ProgressView()
                                .controlSize(.small)
                                .frame(maxWidth: .infinity)
                        }
                    } header: {
                        Text(group.title)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// Why a test failed, in the words the sheet that tries a server uses too.
/// A server that could not be reached looks like a server problem, not a
/// broken app: the screen offers the other servers, or when there is none,
/// adding one (spec 2). Choosing one does not start a test, so that the user
/// sees its privacy notice first.
private struct FailureView: View {
    let failure: TestFailure
    let server: Server
    let others: [ServerChoice]
    let choose: (UUID?) -> Void
    let addServer: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(failure.title(for: server))
            } icon: {
                Image(systemName: "server.rack")
            }
        } description: {
            if let message = failure.message(for: server) {
                Text(message)
            }
        } actions: {
            if failure == .unreachable {
                if others.isEmpty {
                    Button {
                        addServer()
                    } label: {
                        Text("Add Server", comment: "On the Test screen, when the server could not be reached and there is no other: the button that opens the sheet to add a server.")
                    }
                } else {
                    Menu {
                        ForEach(others) { other in
                            Button {
                                choose(other.id)
                            } label: {
                                Text(other.server.shortName)
                                Text(other.server.kindName)
                            }
                        }
                    } label: {
                        Text("Choose Another Server", comment: "On the Test screen, when the server could not be reached: a menu of the other servers, which chooses one to test against.")
                    }
                    .fixedSize()
                }
            }
        }
    }
}
