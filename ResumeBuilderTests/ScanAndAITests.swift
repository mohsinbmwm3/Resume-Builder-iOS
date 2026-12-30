import XCTest
@testable import ResumeBuilder

@MainActor
final class ScanAndAITests: XCTestCase {

    private let sample = [
        "Jordan Rivera",
        "Lead Mobile Engineer",
        "jordan.rivera@example.com | +1 555 010 2048 | Austin, TX",
        "linkedin.com/in/jordanrivera",
        "SUMMARY",
        "Mobile engineer with nine years of experience building apps.",
        "EXPERIENCE",
        "Nova Apps  Jan 2022 – Present",
        "Lead iOS engineer",
        "• Led a squad delivering quarterly releases, improving MAU by",
        "18% and sustaining 99% crash-free sessions.",
        "• Built an offline-first sync engine.",
        "Acme Corp  2018 - 2021",
        "iOS engineer",
        "• Shipped the first Swift codebase.",
        "EDUCATION",
        "State University",
        "B.S., Computer Science",
        "2010 – 2014",
        "SKILLS",
        "Languages: Swift, Kotlin, Java",
        "Tools: Xcode, Git"
    ]

    func testHeaderFields() {
        let parsed = ResumeTextParser.parse(lines: sample)
        XCTAssertEqual(parsed.name, "Jordan Rivera")
        XCTAssertEqual(parsed.headline, "Lead Mobile Engineer")
        XCTAssertEqual(parsed.email, "jordan.rivera@example.com")
        XCTAssertTrue(parsed.phone.contains("555"))
        XCTAssertEqual(parsed.location, "Austin, TX")
        XCTAssertEqual(parsed.links.first?.label, "LinkedIn")
    }

    func testSectionsAreFoundInOrder() {
        let parsed = ResumeTextParser.parse(lines: sample)
        XCTAssertEqual(parsed.sections.map(\.kind), [.summary, .experience, .education, .skills])
    }

    func testExperienceEntriesDatesAndWrappedBullets() throws {
        let parsed = ResumeTextParser.parse(lines: sample)
        let items = try XCTUnwrap(parsed.sections.first { $0.kind == .experience }?.items)
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].headline, "Nova Apps")
        XCTAssertEqual(items[0].subheadline, "Lead iOS engineer")
        XCTAssertNotNil(items[0].start)
        XCTAssertNil(items[0].end, "Present means no end date")
        XCTAssertEqual(items[0].bullets.count, 2)
        XCTAssertTrue(items[0].bullets[0].contains("18% and sustaining"), "wrapped line should join its bullet")
        XCTAssertNotNil(items[1].end)
    }

    func testSkillsCategories() throws {
        let parsed = ResumeTextParser.parse(lines: sample)
        let items = try XCTUnwrap(parsed.sections.first { $0.kind == .skills }?.items)
        XCTAssertEqual(items.map(\.headline), ["Languages", "Tools"])
    }

    func testDateRangeParsing() {
        let (clean, range) = ResumeTextParser.extractDateRange(from: "Designer, Acme  Mar 2019 to Oct 2020")
        XCTAssertEqual(clean, "Designer, Acme")
        XCTAssertNotNil(range?.end)
        XCTAssertNil(ResumeTextParser.extractDateRange(from: "No dates here").range)
    }

    func testNoHeadingsKeepsTextAsSummary() {
        let parsed = ResumeTextParser.parse(lines: ["Sam Lee", "Product designer", "I design things people use every day."])
        XCTAssertEqual(parsed.name, "Sam Lee")
        XCTAssertEqual(parsed.sections.first?.kind, .summary)
    }

    func testEmptyInputIsEmpty() {
        XCTAssertTrue(ResumeTextParser.parse(lines: []).isEmpty)
        XCTAssertTrue(ResumeTextParser.parse(lines: ["", "  ", "3"]).isEmpty)
    }

    func testMakeResumeAppliesTemplateAndOrder() {
        let parsed = ResumeTextParser.parse(lines: sample)
        var layout = ScanLayout()
        layout.hasColor = true
        layout.isTwoColumn = true
        layout.accentHex = "#1565C0"
        let resume = parsed.makeResume(layout: layout)
        XCTAssertEqual(resume.theme.template, .sidebar)
        XCTAssertEqual(resume.theme.accentHex, "#1565C0")
        XCTAssertEqual(resume.orderedSections.map(\.kind), [.summary, .experience, .education, .skills])
        XCTAssertEqual(resume.person.fullName, "Jordan Rivera")
    }

    func testLayoutToTemplateMapping() {
        var l = ScanLayout()
        XCTAssertEqual(l.template, .classic)
        l.isTwoColumn = true
        XCTAssertEqual(l.template, .elegant)
        l.hasColor = true
        XCTAssertEqual(l.template, .sidebar)
        l.hasColoredHeader = true
        XCTAssertEqual(l.template, .profile)
        l.isTwoColumn = false
        XCTAssertEqual(l.template, .banner)
    }

    // MARK: AI helpers (no model needed)

    func testAICleanStripsQuotesAndBullets() {
        XCTAssertEqual(OnDeviceAI.clean("\"• Led a team of 5.\"", singleLine: true), "Led a team of 5.")
        XCTAssertEqual(OnDeviceAI.clean("First line\nSecond line", singleLine: true), "First line")
        XCTAssertEqual(OnDeviceAI.clean("First line\nSecond line", singleLine: false), "First line\nSecond line")
    }

    func testAssistantColorParsing() {
        XCTAssertEqual(AssistantActions.hex(from: "Teal"), "#00897B")
        XCTAssertEqual(AssistantActions.hex(from: "dark blue"), "#1565C0")
        XCTAssertEqual(AssistantActions.hex(from: "#1e88e5"), "#1E88E5")
        XCTAssertNil(AssistantActions.hex(from: "not a color"))
    }

    func testAssistantActionsApplyAndUndo() throws {
        let resume = SampleResume.make()
        resume.theme.template = .modern
        let container = try ModelContainerForTests.make()
        let actions = AssistantActions(resume: resume, context: container.mainContext)

        _ = actions.setAccent("red")
        XCTAssertEqual(resume.theme.accentHex, "#C62828")
        _ = actions.setTextSize(99)
        XCTAssertEqual(resume.theme.bodySize, 13, "text size is clamped")
        _ = actions.setProfileField("email", value: "not-an-email")
        XCTAssertNotEqual(resume.person.email, "not-an-email", "invalid email is rejected")

        actions.undoAll()
        XCTAssertEqual(resume.theme.bodySize, 11)
        XCTAssertNotEqual(resume.theme.accentHex, "#C62828")
    }

    func testAssistantRefusesAccentOnBlackAndWhiteTemplate() throws {
        let resume = SampleResume.make()
        resume.theme.template = .classic
        let container = try ModelContainerForTests.make()
        let actions = AssistantActions(resume: resume, context: container.mainContext)
        let reply = actions.setAccent("blue")
        XCTAssertTrue(reply.contains("black and white"))
    }
}

import SwiftData

enum ModelContainerForTests {
    static func make() throws -> ModelContainer {
        let schema = Schema([Resume.self, SectionModel.self, ItemModel.self, ThemeModel.self,
                             CoverLetter.self, JobApplication.self,
                             CareerProfile.self, CareerItem.self, Achievement.self, CareerSkill.self])
        return try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }
}
