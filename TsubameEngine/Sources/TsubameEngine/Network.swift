import Foundation

/// The network, as the measuring code reaches it.
///
/// URLSession is behind it (``URLSessionNetwork``). Tests put a fake in its place.
protocol Network: Sendable {
    /// Opens a connection of its own: with URLSession, a session of its own.
    /// It does not check the certificates of `uncheckedHosts`, and checks every other host's.
    func makeConnection(uncheckedHosts: Set<String>) -> any Connection
}

/// A connection to a server.
protocol Connection: Sendable {
    /// The body bytes received by all requests on this connection so far, as URLSession counts them.
    var bytesReceived: Int64 { get }

    /// Downloads `address`, and returns the HTTP status once the whole response has arrived.
    ///
    /// It throws if the request fails, and when the calling task is cancelled.
    func download(_ address: URL) async throws -> Int

    /// Cancels what still runs on the connection and closes it.
    func close()
}
