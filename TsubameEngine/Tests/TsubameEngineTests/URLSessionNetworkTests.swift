import Foundation
import Testing
@testable import TsubameEngine

/// The parts of the URLSession side that can be checked without a network.
struct URLSessionNetworkTests {
    @Test("Every session has the settings that keep a measurement honest")
    func sessionSettings() {
        let configured = URLSessionConnection.configuration()
        // An ephemeral configuration has a cookie store of its own; a default one shares the system's.
        #expect(configured.httpCookieStorage !== HTTPCookieStorage.shared)
        #expect(configured.urlCache == nil)
        #expect(configured.requestCachePolicy == .reloadIgnoringLocalAndRemoteCacheData)
        #expect(configured.httpMaximumConnectionsPerHost == 1)
        #expect(configured.usesClassicLoadingMode)
    }

    @Test("A download asks for an uncompressed answer")
    func downloadRequest() {
        let address = URL(string: "http://127.0.0.1:3000/downloading")!
        let request = URLSessionConnection.downloadRequest(address)
        #expect(request.url == address)
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Accept-Encoding") == "identity")
    }

    @Test("A certificate goes unchecked only for a server-trust challenge from one of the unchecked hosts", arguments: [
        ("127.0.0.1", NSURLAuthenticationMethodServerTrust, ["127.0.0.1"], true),
        ("NAS.local", NSURLAuthenticationMethodServerTrust, ["nas.local"], true),
        ("::1", NSURLAuthenticationMethodServerTrust, ["::1"], true),
        ("[::1]", NSURLAuthenticationMethodServerTrust, ["::1"], true),
        // A redirect to another host does not take the mark with it.
        ("example.com", NSURLAuthenticationMethodServerTrust, ["127.0.0.1"], false),
        ("127.0.0.1", NSURLAuthenticationMethodServerTrust, [], false),
        // Only the server's certificate is affected, never another kind of challenge.
        ("127.0.0.1", NSURLAuthenticationMethodHTTPBasic, ["127.0.0.1"], false),
        ("127.0.0.1", NSURLAuthenticationMethodClientCertificate, ["127.0.0.1"], false),
    ] as [(String, String, [String], Bool)])
    func certificateCheck(host: String, method: String, uncheckedHosts: [String], skips: Bool) {
        let space = URLProtectionSpace(host: host, port: 4043, protocol: "https", realm: nil, authenticationMethod: method)
        #expect(URLSessionConnection.skipsCheck(of: space, uncheckedHosts: Set(uncheckedHosts)) == skips)
    }
}
