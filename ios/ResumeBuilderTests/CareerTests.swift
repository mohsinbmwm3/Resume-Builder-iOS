import XCTest
import SwiftData
@testable import ResumeBuilder

@MainActor
final class CareerTests: XCTestCase {

    // MARK: Importer

    func testImportFillsProfileAndDedupes() throws {
        let container = try ModelContainerForTests.make()
        let context = container.mainContext
        let resume = StarterLibrary.all[0].build()

        let first = CareerImporter.importResume(resume, into: context)
        let items = try context.fetch(FetchDescriptor<CareerItem>()).count
        let achievements = try context.fetch(FetchDescriptor<Achievement>()).count
        let skills = try context.fetch(FetchDescriptor<CareerSkill>()).count
        XCTAssertGreaterThan(items, 0)
        XCTAssertGreaterThan(achievements, 0)
        XCTAssertFalse(first.message.isEmpty)
        XCTAssertEqual(CareerStore.profile(in: context).person.fullName, resume.person.fullName)

        // A second import of the same resume adds nothing.
        _ = CareerImporter.importResume(resume, into: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CareerItem>()).count, items)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Achievement>()).count, achievements)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CareerSkill>()).count, skills)
    }

    func testSplitSkills() {
        XCTAssertEqual(CareerImporter.splitSkills("Swift, SwiftUI; Combine • Testing | Git"),
                       ["Swift", "SwiftUI", "Combine", "Testing", "Git"])
        XCTAssertEqual(CareerImporter.splitSkills("Languages: Swift, Go"), ["Swift", "Go"])
        XCTAssertTrue(CareerImporter.splitSkills("  ,; ").isEmpty)
    }

    // MARK: Keywords

    func testKeywordsIgnoreStopWordsAndStem() {
        let words = KeywordExtractor.topKeywords("We are looking for a developer with GraphQL services experience. GraphQL is key.")
        let stems = Set(words.map(\.stem))
        XCTAssertTrue(stems.contains(KeywordExtractor.stem("graphql")))
        XCTAssertFalse(stems.contains("the"))
        XCTAssertEqual(KeywordExtractor.stem("services"), KeywordExtractor.stem("service"))
    }

    // MARK: Tailoring

    private func sample() -> CareerSnapshot {
        let job = CareerItemSnapshot(kind: .job, organization: "Acme", title: "Engineer", start: Date(timeIntervalSince1970: 1_600_000_000))
        return CareerSnapshot(
            person: Person(fullName: "Sam Rivera", headline: "Engineer"),
            summary: "Builds apps.",
            items: [job],
            achievements: [
                AchievementSnapshot(text: "Cut page load time by 30 percent", itemID: job.id),
                AchievementSnapshot(text: "Designed a GraphQL API used by five teams", tags: ["GraphQL"], itemID: job.id),
                AchievementSnapshot(text: "Organised the team lunch", itemID: job.id)
            ],
            skills: [SkillSnapshot(name: "Swift"), SkillSnapshot(name: "GraphQL")])
    }

    func testTailorPrefersMatchingAchievementWhenLimited() {
        let plan = CareerTailor.plan(from: sample(), options: TailorOptions(
            targetTitle: "API engineer", jobDescription: "Looking for GraphQL API experience", bulletsPerRole: 1))
        let bullets = plan.jobs.flatMap(\.bullets)
        XCTAssertEqual(bullets.count, 1)
        XCTAssertTrue(bullets[0].contains("GraphQL"))
        XCTAssertEqual(plan.includedAchievements, 1)
        XCTAssertEqual(plan.totalAchievements, 3)
    }

    func testTailorNeverInventsText() {
        let career = sample()
        let plan = CareerTailor.plan(from: career, options: TailorOptions(
            jobDescription: "Kubernetes Terraform GraphQL", bulletsPerRole: 8))
        let allowed = Set(career.achievements.map(\.text))
        for bullet in plan.jobs.flatMap(\.bullets) { XCTAssertTrue(allowed.contains(bullet), bullet) }
        XCTAssertFalse(plan.matched.map(\.display).joined().lowercased().contains("kubernetes"))
        XCTAssertTrue(plan.missing.map { $0.display.lowercased() }.contains("kubernetes"))
        XCTAssertGreaterThan(plan.coverage, 0)
        XCTAssertLessThan(plan.coverage, 100)
    }

    func testEmptyProfileIsSafe() {
        let empty = CareerSnapshot(person: Person(), summary: "", items: [], achievements: [], skills: [])
        XCTAssertTrue(empty.isEmpty)
        let plan = CareerTailor.plan(from: empty, options: TailorOptions(jobDescription: "Swift developer"))
        XCTAssertEqual(plan.includedAchievements, 0)
        XCTAssertEqual(plan.coverage, 0)
        let resume = CareerTailor.makeResume(from: plan, title: "Empty")
        XCTAssertEqual(resume.title, "Empty")
    }

    func testNoJobDescriptionStillBuildsAResume() {
        let plan = CareerTailor.plan(from: sample(), options: TailorOptions())
        XCTAssertFalse(CareerTailor.makeResume(from: plan, title: "General").sections.isEmpty)
    }
}
