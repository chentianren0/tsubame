import Foundation

extension Server {
    /// Tries the server with one request, as the app does when the user adds a server (spec 3.2). It tells whether the
    /// server answers, and whether its certificate can be verified, or with the mark, whether the system lets the app
    /// accept it unchecked.
    ///
    /// The request is the small request of the server's ping, and for a server in Apple's format a request for its
    /// settings address. It runs on a connection, as a test's requests do, so it fails in the same ways: it passes when
    /// the answer's status is 2xx, throws a ``TestFailure`` otherwise, and throws `CancellationError` when it is
    /// cancelled. It does not wait for the network to become available, so a wrong address fails at once.
    ///
    /// Apple's servers are built in, and the user never adds them, so they are never checked.
    public func check() async throws {
        let request: Request = switch kind {
        case .apple: preconditionFailure("Apple's servers are built in, and never added.")
        case .appleFormat(let settings): .get(settings)
        case .libreSpeed(let address): ClassicAddresses.libreSpeed(address).ping
        case .openSpeedTest(let address): ClassicAddresses.openSpeedTest(address).ping
        case .anyAddress(let download, let upload): ClassicAddresses.anyAddress(download: download, upload: upload).ping
        }
        let connection = Connection(trustsAnyCertificate: skipsCertificateCheck, traffic: Shared(Traffic()))
        defer { connection.close() }
        _ = try await connection.run(request)
    }
}
