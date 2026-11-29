import Foundation

extension Server {
    /// Tries the server, as the app does when the user adds a server (spec 3.2). It tells whether the server answers,
    /// and whether its certificate can be verified, or with the mark, whether the system lets the app accept it
    /// unchecked.
    ///
    /// The request is the small request of the server's ping, and for a server in Apple's format a request for its
    /// settings address. For any address it is followed by the first request of an upload: a POST of a test's first
    /// body to the upload address. The two addresses may be on two hosts, and an upload address often takes nothing
    /// but a POST.
    ///
    /// The requests run on one connection, as a test's requests do, so they fail in the same ways: the check passes
    /// when each answer's status is 2xx, throws the ``TestFailure`` of the first request that fails, and throws
    /// `CancellationError` when it is cancelled. An answer that should be small and is not fails as a wrong answer, so
    /// a large file entered as a settings address fails at once. It does not wait for the network to become available, so a wrong
    /// address fails at once.
    ///
    /// Apple's servers are built in, and the user never adds them, so they are never checked.
    public func check() async throws {
        let requests: [Request] = switch kind {
        case .apple:
            preconditionFailure("Apple's servers are built in, and never added.")
        case .appleFormat(let settings):
            [.get(settings)]
        case .libreSpeed(let address):
            [ClassicAddresses.libreSpeed(address).ping]
        case .openSpeedTest(let address):
            [ClassicAddresses.openSpeedTest(address).ping]
        case .anyAddress(let download, let upload):
            [ClassicAddresses.anyAddress(download: download, upload: upload).ping,
             .post(upload, body: Data(count: Settings.smallestUploadBody))]
        }
        let connection = Connection(trustsAnyCertificate: skipsCertificateCheck, traffic: Shared(Traffic()))
        defer { connection.close() }
        for request in requests {
            _ = try await connection.run(request)
        }
    }
}
