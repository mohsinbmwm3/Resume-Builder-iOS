import Aether
import XCTest
@testable import ResumeBuilder

final class NetworkWiringTests: XCTestCase {
    func testConnectionMessageNamesTheURLErrorCode() {
        let message = AppNetwork.connectionMessage(for: NetworkError.transport(URLError(.timedOut)))
        XCTAssertTrue(message.contains("\(URLError.Code.timedOut.rawValue)"))
        XCTAssertTrue(message.contains("Check your connection"))
    }

    func testOtherFailuresGetAGenericMessage() {
        let message = AppNetwork.connectionMessage(for: NetworkError.invalidURL)
        XCTAssertEqual(message, "Couldn't reach the server. Check your connection.")
    }

    func testExternalClientNeverNeedsABaseURL() async {
        // A relative path has nowhere to go without a base URL, so it must fail fast rather than reach the network.
        do {
            _ = try await AppNetwork.external.send(Endpoint(path: "v1/me"))
            XCTFail("Expected an invalid URL error")
        } catch NetworkError.invalidURL {
            // expected
        } catch {
            XCTFail("Wrong error: \(error)")
        }
    }
}
