import Foundation
import Testing
@testable import TsubameEngine

/// The parts of the URLSession side that can be checked without a network.
struct URLSessionNetworkTests {
    @Test("Every session has the settings that keep a measurement honest")
    func sessionSettings() {
        let configuration = URLSessionConnection.configuration()
        #expect(configuration.urlCache == nil)
        #expect(configuration.requestCachePolicy == .reloadIgnoringLocalAndRemoteCacheData)
        #expect(configuration.httpMaximumConnectionsPerHost == 1)
        #expect(configuration.usesClassicLoadingMode)
    }

    @Test("Each session gets a configuration of its own")
    func newConfigurationEachTime() {
        #expect(URLSessionConnection.configuration() !== URLSessionConnection.configuration())
    }

    @Test("A download asks for an uncompressed answer")
    func downloadRequest() {
        let address = URL(string: "http://127.0.0.1:3000/downloading")!
        let request = URLSessionConnection.downloadRequest(address)
        #expect(request.url == address)
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Accept-Encoding") == "identity")
    }
}
