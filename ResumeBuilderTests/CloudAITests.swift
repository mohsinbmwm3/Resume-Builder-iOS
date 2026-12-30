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

    // MARK: Usage

    func testServerUsageParsesProxyResponse() {
        let json: [String: Any] = ["used": 30, "limit": 40, "remaining": 10, "resetsAt": "2026-12-31T00:00:00.000Z"]
        let usage = ServerUsage(json: json)
        XCTAssertEqual(usage?.used, 30)
        XCTAssertEqual(usage?.remaining, 10)
        XCTAssertTrue(usage?.isLow ?? false)
        XCTAssertFalse(usage?.isExhausted ?? true)
        XCTAssertNil(ServerUsage(json: ["used": 1]))
        XCTAssertNil(ServerUsage(json: nil))
    }

    func testServerUsageStates() {
        let reset = Date().addingTimeInterval(3600)
        let fresh = ServerUsage(used: 0, limit: 40, resetsAt: reset)
        XCTAssertFalse(fresh.isLow)
        XCTAssertEqual(ServerUsage(used: 30, limit: 40, resetsAt: reset).remaining, 10)
        XCTAssertTrue(ServerUsage(used: 30, limit: 40, resetsAt: reset).isLow)
        XCTAssertTrue(ServerUsage(used: 40, limit: 40, resetsAt: reset).isExhausted)
        XCTAssertEqual(ServerUsage(used: 50, limit: 40, resetsAt: reset).remaining, 0)
    }

    func testStaleServerUsageResetsToFullAllowance() {
        AIUsage.recordServer(ServerUsage(used: 40, limit: 40, resetsAt: Date().addingTimeInterval(-60)))
        XCTAssertEqual(AIUsage.server?.used, 0)
        XCTAssertEqual(AIUsage.server?.limit, 40)
    }

    func testLocalCountersIncrease() {
        let beforeDevice = AIUsage.todayOnDevice, beforeCloud = AIUsage.todayCloud, beforeAll = AIUsage.lifetime
        AIUsage.recordUse(.onDevice)
        AIUsage.recordUse(.cloud)
        AIUsage.recordUse(.cloud)
        XCTAssertEqual(AIUsage.todayOnDevice, beforeDevice + 1)
        XCTAssertEqual(AIUsage.todayCloud, beforeCloud + 2)
        XCTAssertEqual(AIUsage.lifetime, beforeAll + 3)
    }
}
