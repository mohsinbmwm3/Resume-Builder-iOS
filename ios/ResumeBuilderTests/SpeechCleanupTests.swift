import XCTest
@testable import ResumeBuilder

final class SpeechCleanupTests: XCTestCase {

    func testBulletsSplitIntoSentencesAndDropFillers() {
        let lines = SpeechCleanup.clean(
            "um so I built the offline sync engine. uh it cut failed writes by forty percent and then I mentored two juniors",
            target: .bullets)
        XCTAssertEqual(lines.count, 3)
        XCTAssertEqual(lines[0], "Built the offline sync engine.")
        XCTAssertTrue(lines[1].hasPrefix("It cut failed writes"))
        XCTAssertTrue(lines[2].hasPrefix("Mentored two juniors"))
    }

    func testBulletsDropLeadingI() {
        XCTAssertEqual(SpeechCleanup.clean("I led a team of five engineers", target: .bullets), ["Led a team of five engineers."])
    }

    func testTitleIsExtractedAndTitleCased() {
        XCTAssertEqual(SpeechCleanup.clean("I'm a senior ios engineer", target: .title), ["Senior Ios Engineer"])
        XCTAssertEqual(SpeechCleanup.clean("my job title is lead of product design", target: .title), ["Lead of Product Design"])
    }

    func testTitleKeepsSpokenAcronymsAsIs() {
        XCTAssertEqual(SpeechCleanup.titleCase("senior QA engineer"), "Senior QA Engineer")
    }

    func testSummaryIsOneSentenceCasedParagraph() {
        let result = SpeechCleanup.clean("I have nine years of mobile experience and I love shipping fast", target: .summary)
        XCTAssertEqual(result.count, 1)
        XCTAssertTrue(result[0].hasPrefix("Nine years"))
        XCTAssertTrue(result[0].hasSuffix("."))
    }

    func testEmptyOrOnlyFillersGivesNothing() {
        XCTAssertTrue(SpeechCleanup.clean("", target: .bullets).isEmpty)
        XCTAssertTrue(SpeechCleanup.clean("um uh", target: .title).isEmpty)
    }
}
