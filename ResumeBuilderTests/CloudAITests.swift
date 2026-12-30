import XCTest
@testable import ResumeBuilder

final class CloudAITests: XCTestCase {

    override func tearDown() {
        for p in CloudProvider.allCases {
            CloudAI.setKey("", for: p)
            AISettings.setModel("", for: p)
        }
        AISettings.mode = .auto
        AISettings.provider = .gemini
        super.tearDown()
    }

    func testDefaultModelsAreUsedUntilChanged() {
        for p in CloudProvider.allCases {
            XCTAssertEqual(AISettings.model(for: p), p.defaultModel)
        }
        AISettings.setModel("my-model", for: .groq)
        XCTAssertEqual(AISettings.model(for: .groq), "my-model")
        AISettings.setModel("", for: .groq)
        XCTAssertEqual(AISettings.model(for: .groq), CloudProvider.groq.defaultModel)
    }

    func testKeyRoundTripAndIsConfigured() {
        AISettings.provider = .groq
        XCTAssertFalse(CloudAI.isConfigured)
        CloudAI.setKey("  abc123  ", for: .groq)
        XCTAssertEqual(CloudAI.key(for: .groq), "abc123")
        XCTAssertTrue(CloudAI.isConfigured)
        XCTAssertEqual(CloudAI.key(for: .gemini), "")
        CloudAI.setKey("", for: .groq)
        XCTAssertFalse(CloudAI.isConfigured)
    }

    func testOnDeviceOnlyIgnoresCloudKey() {
        AISettings.mode = .onDeviceOnly
        CloudAI.setKey("abc", for: AISettings.provider)
        XCTAssertEqual(OnDeviceAI.isAvailable, OnDeviceAI.deviceAvailable)
    }

    func testCloudOnlyWithKeyIsAvailable() {
        AISettings.mode = .cloudOnly
        CloudAI.setKey("abc", for: AISettings.provider)
        XCTAssertTrue(OnDeviceAI.isAvailable)
    }

    func testRespondWithoutKeyThrows() async {
        AISettings.mode = .cloudOnly
        do {
            _ = try await OnDeviceAI.respond(instructions: "x", prompt: "y")
            XCTFail("Expected an error")
        } catch {
            XCTAssertFalse(error.localizedDescription.isEmpty)
        }
    }
}
