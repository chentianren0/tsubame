import Foundation
import SwiftData
import SwiftUI
import TsubameEngine

/// A server the user added (spec 3.2), kept in the app's store beside the
/// results. Apple's servers are built in and are not stored.
///
/// The store keeps `server` in the engine's own `Codable` form, as
/// `StoredResult` does, and the same rules keep stored servers decoding once
/// the app has shipped: see `StoredResult`.
@Model
final class StoredServer {
    /// What the user's choice of server remembers, so that the choice
    /// outlives an edit of the server.
    @Attribute(.unique) private(set) var id: UUID
    /// When the user added the server. Servers are listed in this order.
    private(set) var added: Date
    /// The server, with the mark that its certificate is not checked when the
    /// user chose it.
    @Attribute(.codable) var server: Server

    init(_ server: Server) {
        id = UUID()
        added = .now
        self.server = server
    }
}

extension StoredServer {
    /// The user default that remembers the user's choice of server: the `id`
    /// of a server the user added, or empty for Apple's servers, the default.
    /// A chosen server that was removed leaves Apple's servers chosen.
    static let chosenKey = "chosenServer"
}

/// The server that Start tests against: the chosen one among the servers the
/// user added, or Apple's servers. A chosen server that was removed leaves
/// Apple's servers chosen. Every view that shows or starts the next test reads
/// it, so that they agree on the server.
@propertyWrapper
struct ChosenServer: DynamicProperty {
    @Query private var servers: [StoredServer]
    @AppStorage(StoredServer.chosenKey) private var chosenID = ""

    var wrappedValue: Server {
        servers.first { $0.id.uuidString == chosenID }?.server ?? .apple
    }
}
