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
/// user looks elsewhere, and so that what it ends with is saved wherever the
/// user is. A test that ends with a result saves it to History, and one that
/// fails saves why (issue 90); one that is stopped saves nothing: the user
/// ended it.
@Observable
final class TestRunner {
    enum State: Equatable {
        /// No test is running, and there is nothing to show from the last one:
        /// none has run, or it was stopped.
        case ready
        /// A test is running, and has measured this so far.
        case running(RunningTest)
        /// The last test ended with this result, on this kind of connection.
        case finished(TestResult, ConnectionKind?)
        /// The last test, against this server, failed.
        case failed(TestFailure, Server)
    }

    private(set) var state = State.ready {
        didSet {
            if isRunning != oldValue.isRunning {
                keepsScreenOn(isRunning)
            }
        }
    }

    /// The kind of connection the device is on now, or nil when it is none of
    /// the three.
    private(set) var connection: ConnectionKind?

    /// The server of a test that waits for the user's answer to the question
    /// about mobile data (spec 3.4), or nil when none does.
    var question: Server?

    /// Whether the last result could not be saved to History.
    var saveFailed = false

    @ObservationIgnored private var test: Task<Void, Never>?
    /// When the last test was stopped.
    @ObservationIgnored private var stopped = Date.distantPast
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
                self?.connection = ConnectionKind(path)
            }
        }
    }

    var isRunning: Bool {
        state.isRunning
    }

    /// Whether the connection is what the system calls expensive: mobile
    /// data, or an iPhone's Personal Hotspot, which a Mac or an iPad may be
    /// joined to (spec 3.4).
    private var isOnMobileData: Bool {
        path?.isExpensive ?? false
    }

    /// Starts a test against a server. On mobile data it asks first, unless
    /// the user turned the question off in Settings (spec 3.4): the test then
    /// waits in `question` for `run`.
    func start(_ server: Server) {
        guard !isRunning else { return }
        #if DEBUG
        if let sample = SampleTest.chosen {
            play(sample)
            return
        }
        #endif
        let asks = UserDefaults.standard.object(forKey: MobileData.asksKey) as? Bool ?? true
        if asks && isOnMobileData {
            question = server
        } else {
            run(server)
        }
    }

    /// Starts a test against a server without asking. The kind of connection
    /// the result records is the one the test starts on.
    func run(_ server: Server) {
        guard !isRunning else { return }
        run({ SpeedTest.run(server) }, against: server, on: connection, saves: true)
    }

    /// Stops the running test: the engine ends every transfer within a
    /// fraction of a second, and nothing is saved.
    func stop() {
        guard isRunning else { return }
        test?.cancel()
        test = nil
        stopped = .now
        state = .ready
    }

    /// Forgets a failure, once the user chooses another server or edits the
    /// chosen one: what it said was about the server before.
    func clearFailure() {
        if case .failed = state {
            state = .ready
        }
    }

    #if DEBUG
    /// Shows a sample result (spec 4) as the result of the last test, without
    /// running one. It is not saved.
    func show(_ sample: ResultsExport.Entry) {
        guard !isRunning else { return }
        state = .finished(sample.test, sample.connection)
    }

    /// Plays a sample test (spec 4) through the path of a real one, without
    /// the network. Neither its result nor its failure is saved.
    private func play(_ sample: SampleTest) {
        run({ sample.updates() }, against: sample.server, on: sample.connection, saves: false)
    }
    #endif

    /// Runs a test from its updates, which begin when they are asked for, to
    /// its result or its failure. The kept failure starts when the test
    /// begins, as the engine's result does.
    private func run(
        _ updates: @escaping () -> AsyncThrowingStream<TestUpdate, any Error>,
        against server: Server,
        on connection: ConnectionKind?,
        saves: Bool
    ) {
        guard !isRunning else { return }
        // A test that follows a stopped one begins a step after the stop.
        // Data of the stopped test may still be on the line for a moment,
        // and would be measured with the new test's idle numbers. The screen
        // shows the new test at once, reaching its server.
        let begins = max(.now, stopped + SpeedTest.step)
        var running = RunningTest(server: server, connection: connection, started: begins)
        state = .running(running)
        test = Task {
            do {
                try await Task.sleep(for: .seconds(begins.timeIntervalSinceNow))
                for try await update in updates() {
                    // A stopped test has already left its state, and must
                    // not come back with a reading or a result.
                    guard !Task.isCancelled else { return }
                    switch update {
                    case .reading(let metric, let reading):
                        // The times behind a number arrive up to 200 a
                        // second, and seldom change what there is to show.
                        if running.add(reading, of: metric) {
                            state = .running(running)
                        }
                    case .finished(let result):
                        // A result that cannot be saved is still shown, and
                        // the user is told.
                        if saves, !keep(StoredResult(result, connection: connection)) {
                            saveFailed = true
                        }
                        state = .finished(result, connection)
                    }
                }
            } catch {
                // A stopped test keeps nothing, and its state is already left.
                guard !Task.isCancelled else { return }
                // The engine ends a test only with a `TestFailure`.
                let failure = error as? TestFailure ?? .unreachable
                if saves {
                    // A failure that cannot be saved is still shown, and the
                    // user is not told: the Test screen says that the test
                    // failed and why, and the alert speaks of a result.
                    _ = keep(StoredFailure(failure, server: server, date: begins, duration: Date.now.timeIntervalSince(begins), connection: connection))
                }
                state = .failed(failure, server)
            }
        }
    }

    /// Saves a test to History, and says whether it could be saved.
    private func keep(_ test: some PersistentModel) -> Bool {
        store.insert(test)
        do {
            try store.save()
            return true
        } catch {
            store.rollback()
            return false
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

extension TestRunner.State {
    var isRunning: Bool {
        if case .running = self { true } else { false }
    }
}

/// A running test, as far as the Test screen shows it: where it is, and the
/// speed of each direction so far. Its other numbers come with its result.
struct RunningTest: Equatable {
    let server: Server
    /// The kind of connection the test started on.
    let connection: ConnectionKind?
    /// The moment the test started, which places the present among the times
    /// of its readings.
    let started: Date

    /// The group the test is measuring. Every test measures its idle numbers
    /// first, starting with the request that reaches the server.
    private(set) var group = MetricGroup.idle
    private(set) var download: SpeedRecord?
    private(set) var upload: SpeedRecord?

    /// Takes in a reading, and says whether it changed what there is to show.
    /// For the screen, a direction begins with the first reading of its
    /// group.
    mutating func add(_ reading: Reading, of metric: Metric) -> Bool {
        var changed = false
        if group != metric.group {
            group = metric.group
            changed = true
            // A classic test's first reading of a direction is a ping, taken
            // as its answer arrives: the direction began as it was sent.
            let isPing = metric == .downloadBusyPing || metric == .uploadBusyPing
            let began = isPing ? reading.time - reading.value / 1000 : reading.time
            switch group {
            case .download:
                download = SpeedRecord(began: began)
            case .upload:
                download?.end(at: reading.time)
                upload = SpeedRecord(began: began)
            case .idle:
                break
            }
        }
        switch metric {
        case .downloadSpeed:
            download?.add(reading)
            changed = true
        case .uploadSpeed:
            upload?.add(reading)
            changed = true
        default:
            break
        }
        return changed
    }
}

/// The speed of one direction over its time: what the direction's line draws.
/// A result's page draws other readings with the same line.
struct SpeedRecord: Equatable {
    /// When the direction began, in seconds from the start of the test.
    private(set) var began: TimeInterval
    /// The direction's speed readings, oldest first: the average each step.
    private(set) var readings: [Reading] = []
    /// When the direction stopped being measured, in seconds from the start
    /// of the test, or nil while it is measured. Its line stands at that
    /// moment from then on.
    private(set) var ended: TimeInterval?

    /// The record of a direction that has just begun.
    init(began: TimeInterval) {
        self.began = began
    }

    /// The record of a direction in the result of a test that ended at a
    /// time, or nil for a direction without a reading.
    init?(_ speed: MetricResult?, ended: TimeInterval) {
        guard let speed, let first = speed.readings.first else { return nil }
        began = first.time
        speed.readings.forEach { add($0) }
        self.ended = ended
    }

    /// The record of readings that span their own time, ended: the line of a
    /// ping on a result's page.
    init(_ readings: [Reading]) {
        began = readings.first?.time ?? 0
        self.readings = readings
        ended = readings.last?.time ?? began
    }

    /// Takes in the direction's next reading. The first one comes a step
    /// after the direction began, which may be before the screen learned of
    /// it: Apple's test reports nothing of a direction before its first speed.
    mutating func add(_ reading: Reading) {
        began = min(began, reading.time - SpeedTest.step)
        readings.append(reading)
    }

    /// Ends the direction: the test has moved on.
    mutating func end(at time: TimeInterval) {
        ended = time
    }

    /// The direction's speed: its newest reading.
    var speed: Double? {
        readings.last?.value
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
