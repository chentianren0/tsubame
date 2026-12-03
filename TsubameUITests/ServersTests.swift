import Foundation
import Network
import Testing
import XCUIAutomation

extension InterfaceTests {
    /// The Servers sheet's task (issue 69): add a server, choose it, and
    /// remove it. None of these mistakes shows without the screen: a server
    /// that cannot be added, a choice that does not reach the status line, and
    /// a removed server that stays chosen.
    ///
    /// The app tries a server with a real request before it keeps it, so the
    /// test serves one on the loopback: a LibreSpeed server, as far as that
    /// request goes. The servers that other runs left in the app's store stay
    /// as they are.
    @MainActor
    struct ServersTests {
        let app = XCUIApplication.tsubame

        @Test func addChooseAndRemoveAServer() async throws {
            let server = try await LoopbackServer.start()
            defer { server.stop() }
            let name = "127.0.0.1:\(server.port)"
            app.launchArguments = ["-showsWelcome", "NO"]
            app.launch()

            // The status line opens the sheet, and Add Server its page.
            press(statusLine)
            press(app.buttons["Add Server"])
            chooseType("LibreSpeed")
            let address = app.textFields.firstMatch
            press(address)
            address.typeText("http://\(name)/")
            press(barButton("Add"))

            // The server was tried and kept, and it is chosen.
            let added = row(name)
            #expect(added.waitForExistence(timeout: 10))
            #expect(added.isSelected)

            // A tap on a row chooses it.
            press(row("Apple"))
            #expect(row("Apple").isSelected)
            #expect(!added.isSelected)
            press(added)
            #expect(added.isSelected)
            press(barButton("Done"))
            #expect(statusLine.label.hasPrefix(name))

            // Removing the chosen server leaves Apple's servers chosen.
            press(statusLine)
            press(app.buttons.matching(NSPredicate(format: "label == 'Edit Server' AND value == %@", name)).firstMatch)
            // A tap while the page still slides in is lost.
            try await Task.sleep(for: .seconds(1))
            press(app.buttons["Remove Server"])
            let confirm = questionsButton("Remove Server")
            #expect(confirm.waitForExistence(timeout: 5))
            press(confirm)
            #expect(row("Apple").waitForExistence(timeout: 5))
            #expect(!added.exists)
            #expect(row("Apple").isSelected)
            press(barButton("Done"))
            #expect(statusLine.label.hasPrefix("Apple"))
        }

        /// The status line on the Test screen, a button at rest.
        private var statusLine: XCUIElement {
            app.buttons["statusLine"]
        }

        /// A server's row in the Servers sheet: its name, then its kind.
        private func row(_ name: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name),")).firstMatch
        }

        /// A button in the bar of the sheet's page: at its top on iPhone and
        /// iPad, at its bottom on the Mac.
        private func barButton(_ title: String) -> XCUIElement {
            #if os(macOS)
            app.sheets.buttons[title]
            #else
            app.navigationBars.buttons[title]
            #endif
        }

        /// Chooses the type of server on the page that adds one.
        private func chooseType(_ kind: String) {
            #if os(macOS)
            let picker = app.popUpButtons.firstMatch
            #expect(picker.waitForExistence(timeout: 5))
            picker.click()
            app.menuItems[kind].click()
            #else
            // The picker reads its label and its choice as one: "Type, LibreSpeed".
            let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Type,'")).firstMatch
            #expect(picker.waitForExistence(timeout: 5))
            picker.tap()
            app.buttons[kind].tap()
            #endif
        }

        /// The button of the question before an action, which bears the
        /// action's name too: in a popover on iPhone and iPad, and on the Mac
        /// the last of the buttons with that name.
        private func questionsButton(_ title: String) -> XCUIElement {
            #if os(macOS)
            let buttons = app.buttons.matching(NSPredicate(format: "label == %@", title))
            #expect(buttons.element(boundBy: 1).waitForExistence(timeout: 5))
            return buttons.element(boundBy: buttons.count - 1)
            #else
            return app.popovers.buttons[title]
            #endif
        }

        private func press(_ element: XCUIElement) {
            #expect(element.waitForExistence(timeout: 5))
            #if os(macOS)
            // A test on the Mac does not scroll by itself: the last rows of a
            // long list are below the sheet's edge.
            for _ in 0..<10 where !element.isHittable {
                app.sheets.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -100)
            }
            element.click()
            #else
            element.tap()
            #endif
        }
    }
}

/// A web server on the loopback that answers every request with an empty
/// `200 OK`, as LibreSpeed answers the request that tries it.
private final class LoopbackServer: Sendable {
    let port: UInt16
    private let listener: NWListener

    private init(listener: NWListener, port: UInt16) {
        self.listener = listener
        self.port = port
    }

    static func start() async throws -> LoopbackServer {
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .loopback
        let listener = try NWListener(using: parameters)
        let queue = DispatchQueue(label: "LoopbackServer")
        listener.newConnectionHandler = { connection in
            connection.start(queue: queue)
            answer(connection, after: Data())
        }
        let port: UInt16 = try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    listener.stateUpdateHandler = nil
                    continuation.resume(returning: listener.port?.rawValue ?? 0)
                case .failed(let error):
                    listener.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }
        return LoopbackServer(listener: listener, port: port)
    }

    func stop() {
        listener.cancel()
    }

    /// Reads a request to the end of its head, answers it, and closes the
    /// connection.
    private static func answer(_ connection: NWConnection, after received: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isComplete, error in
            let received = received + (data ?? Data())
            if received.range(of: Data("\r\n\r\n".utf8)) != nil {
                let response = Data("HTTP/1.1 200 OK\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8)
                connection.send(content: response, completion: .contentProcessed { _ in
                    connection.cancel()
                })
            } else if isComplete || error != nil {
                connection.cancel()
            } else {
                answer(connection, after: received)
            }
        }
    }
}
