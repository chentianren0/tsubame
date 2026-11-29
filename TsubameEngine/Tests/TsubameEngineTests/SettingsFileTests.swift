import Foundation
import Testing
@testable import TsubameEngine

// The files here follow draft 8.1, Apple's settings file, and issue 24's rules for reading it.

@Suite struct SettingsFileTests {
    /// One of the networks behind Apple's address offers only HTTP/1.1, and its file has the upload address under
    /// Apple's older name only. Read in its place, it gives the server the classic test there rather than a failure.
    @Test func olderNameIsReadWhereTheNameIsMissing() throws {
        let file = """
            {"version": 1, "test_endpoint": "edge.example.com", "urls": {
              "small_download_url": "https://example.com/small",
              "large_download_url": "https://example.com/large",
              "https_upload_url": "https://example.com/slurp"}}
            """
        let addresses = try ResponsivenessAddresses(settings: Data(file.utf8))
        #expect(addresses.small.absoluteString == "https://example.com/small")
        #expect(addresses.large.absoluteString == "https://example.com/large")
        #expect(addresses.upload.absoluteString == "https://example.com/slurp")
    }

    /// Refused, as the server having answered wrongly: a version other than 1, an address missing under both names,
    /// addresses on two hosts, and an address that is not `https`.
    @Test func serverIsRefused() {
        let urls = { (upload: String) in
            #""small_download_url": "https://example.com/small", "large_download_url": "https://example.com/large", "upload_url": "\#(upload)""#
        }
        let files = [
            #"{"version": 2, "urls": {\#(urls("https://example.com/slurp"))}}"#,
            #"{"version": 1, "urls": {"small_download_url": "https://example.com/small", "large_download_url": "https://example.com/large"}}"#,
            #"{"version": 1, "urls": {\#(urls("https://upload.example.com/slurp"))}}"#,
            #"{"version": 1, "urls": {\#(urls("http://example.com/slurp"))}}"#,
        ]
        for file in files {
            #expect(throws: TestFailure.wrongAnswer, "\(file)") {
                try ResponsivenessAddresses(settings: Data(file.utf8))
            }
        }
    }
}
