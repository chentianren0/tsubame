import Foundation
import Network
import SwiftData
import TsubameEngine
#if canImport(UIKit)
import UIKit
#endif

/// The test the app runs (spec 3.1 and issue 26), one at a time for the whole
/// app: on iPad, every window shows the same test.
///
/// It holds the test, not the Test screen, so that the test goes on while the
/// user looks at History, and so that its result is saved wherever the user
/// is when it ends. A test that ends with a result saves it to History; one
/// that is stopped saves nothing, and neither does one that fails.
@Observable
final class TestRunner {
    enum State {
        /// No test is running, and there is nothing to show from the last one:
        /// none has run, or it was stopped.
        case ready
        /// A test is running. Its readings so far are in `live`.
        case running
        /// The last test ended with this result, on this kind of connection.
        case finished(TestResult, ConnectionKind?)
        /// The last test, against this server, failed.
        case failed(TestFailure, Server)
    }

    private(set) var state = State.ready {
        didSet { keepsScreenOn(isRunning) }
    }

    /// The readings of the running test. They change many times a second, so
    /// they are apart from `state`, and only the view that shows them is
    /// redrawn with them.
    private(set) var live = LiveReadings()

    /// Whether the last result could not be saved to History.
    var saveFailed = false

    @ObservationIgnored private var test: Task<Void, Never>?
    @ObservationIgnored private let store: ModelContext
    /// The path the device's connections take, as the system last reported
    /// it. The system reports it as soon as the monitor starts, so it is
    /// known before the user can press Start.
    @ObservationIgnored private var path: NWPath?

    init(store: ModelContext) {
        self.store = store
        Task { [weak self] in
            for await path in NWPathMonitor() {
                self?.path = path
            }
        }
    }

    var isRunning: Bool {
        if case .running = state { true } else { false }
    }

    /// Whether the connection is what the system calls expensive: mobile
    /// data, or an iPhone's Personal Hotspot, which a Mac or an iPad may be
    /// joined to (spec 3.4).
    var isOnMobileData: Bool {
        path?.isExpensive ?? false
    }

    /// Starts a test against a server. The kind of connection the result
    /// records is the one the test starts on.
    func start(_ server: Server) {
        guard !isRunning else { return }
        let connection = path.flatMap(ConnectionKind.init)
        live = LiveReadings()
        state = .running
        test = Task {
            do {
                for try await update in SpeedTest.run(server) {
                    // A stopped test has already left its state, and must
                    // not come back with a reading or a result.
                    guard !Task.isCancelled else { return }
                    switch update {
                    case .reading(let metric, let reading):
                        var live = live
                        if live.add(reading, of: metric) {
                            self.live = live
                        }
                    case .finished(let result):
                        save(result, connection: connection)
                        state = .finished(result, connection)
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                // The engine ends a test only with a `TestFailure`.
                state = .failed(error as? TestFailure ?? .unreachable, server)
            }
        }
    }

    /// Stops the running test: the engine ends every transfer within a
    /// fraction of a second, and nothing is saved.
    func stop() {
        guard isRunning else { return }
        test?.cancel()
        test = nil
        state = .ready
    }

    /// Forgets a failure, once the user chooses another server: what it said
    /// was about the server before.
    func clearFailure() {
        if case .failed = state {
            state = .ready
        }
    }

    /// Saves a result to History. If it cannot be saved, the result is still
    /// shown, and the user is told.
    private func save(_ result: TestResult, connection: ConnectionKind?) {
        store.insert(StoredResult(result, connection: connection))
        do {
            try store.save()
        } catch {
            store.rollback()
            saveFailed = true
        }
    }

    /// Keeps the screen of an iPhone or an iPad from locking while a test
    /// runs. A test takes up to about 40 seconds, longer than the shortest
    /// auto-lock, and a locked app stops its test.
    private func keepsScreenOn(_ isOn: Bool) {
        #if canImport(UIKit)
        UIApplication.shared.isIdleTimerDisabled = isOn
        #endif
    }
}

/// What a running test has measured so far: the latest reading of each of the
/// main numbers on a result's page, and the group of numbers it is measuring.
struct LiveReadings {
    /// The latest reading of each main number that has one, in its metric's
    /// unit.
    private(set) var latest: [Metric: Double] = [:]
    /// The group the test is measuring. Every test measures its idle numbers
    /// first, starting with the request that reaches the server.
    private(set) var group = MetricGroup.idle

    /// Takes in a reading, and says whether what the screen shows changed.
    /// The times behind a number arrive up to 200 a second, and only move the
    /// group along: they are on the number's page once the test ends.
    mutating func add(_ reading: Reading, of metric: Metric) -> Bool {
        var changed = false
        if group != metric.group {
            group = metric.group
            changed = true
        }
        if !metric.isTime {
            latest[metric] = reading.value
            changed = true
        }
        return changed
    }
}

extension ConnectionKind {
    /// The kind of connection a path takes, or nil when it is none of the
    /// three (issue 26). A Mac or an iPad joined to an iPhone's hotspot is on
    /// Wi-Fi, which is true; the hotspot makes the path expensive instead. A
    /// path through a VPN uses the interface beneath it.
    init?(_ path: NWPath) {
        if path.usesInterfaceType(.wifi) {
            self = .wifi
        } else if path.usesInterfaceType(.wiredEthernet) {
            self = .wired
        } else if path.usesInterfaceType(.cellular) {
            self = .mobile
        } else {
            return nil
        }
    }
}
