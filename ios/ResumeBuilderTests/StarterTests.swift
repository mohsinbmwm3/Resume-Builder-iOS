import XCTest
import PDFKit
@testable import ResumeBuilder

final class StarterTests: XCTestCase {

    func testThereAreTwentyStartersWithUniqueIDs() {
        XCTAssertEqual(StarterLibrary.all.count, 20)
        XCTAssertEqual(Set(StarterLibrary.all.map(\.id)).count, StarterLibrary.all.count)
        XCTAssertNotNil(StarterLibrary.starter(id: StarterLibrary.defaultID))
    }

    func testEveryStarterIsFictionalAndComplete() {
        for starter in StarterLibrary.all {
            let resume = starter.build()
            let p = resume.person
            let name = starter.profession

            XCTAssertFalse(p.fullName.isEmpty, name)
            XCTAssertFalse(p.headline.isEmpty, name)
            XCTAssertTrue(p.email.hasSuffix("@example.com"), "\(name) email must use example.com")
            XCTAssertTrue(p.phone.contains("555-01"), "\(name) phone must use the reserved 555-01xx range")
            XCTAssertFalse(p.location.isEmpty, name)

            let kinds = Set(resume.sections.map(\.kind))
            XCTAssertTrue(kinds.isSuperset(of: [.summary, .skills, .experience, .education]), name)
            for section in resume.sections {
                XCTAssertFalse(section.items.isEmpty, "\(name) has an empty \(section.title)")
            }
            let experience = resume.sections.first { $0.kind == .experience }
            XCTAssertGreaterThanOrEqual(experience?.items.count ?? 0, 2, name)
            XCTAssertTrue(experience?.items.contains { !$0.bullets.isEmpty } ?? false, name)

            for link in p.links {
                XCTAssertTrue(link.url.contains("example.com"), "\(name) link must use example.com")
            }
        }
    }

    func testEveryStarterRendersInItsSuggestedTemplate() {
        for starter in StarterLibrary.all {
            let resume = starter.build()
            resume.theme.templateRaw = starter.template.rawValue
            let data = PDFExport.makeData(document: ResumeDocument(resume: resume),
                                          style: ResumeStyle(theme: resume.theme), title: starter.profession)
            XCTAssertGreaterThanOrEqual(PDFDocument(data: data)?.pageCount ?? 0, 1, starter.profession)
        }
    }

    func testSamplesAreNotLongerThanTwoPages() {
        for starter in StarterLibrary.all {
            let resume = starter.build()
            resume.theme.templateRaw = starter.template.rawValue
            let data = PDFExport.makeData(document: ResumeDocument(resume: resume),
                                          style: ResumeStyle(theme: resume.theme), title: "")
            XCTAssertLessThanOrEqual(PDFDocument(data: data)?.pageCount ?? 99, 2, "\(starter.profession) runs long")
        }
    }

    func testEveryStarterWorksInEveryTemplate() {
        for starter in StarterLibrary.all {
            let document = ResumeDocument(resume: starter.build())
            for template in ResumeTemplate.allCases {
                var style = ResumeStyle.fallback
                style.template = template
                let data = PDFExport.makeData(document: document, style: style, title: "")
                XCTAssertNotNil(PDFDocument(data: data), "\(starter.profession) in \(template.displayName)")
            }
        }
    }

    func testCategoriesCoverEveryStarter() {
        let covered = StarterLibrary.categories.flatMap { c in StarterLibrary.all.filter { $0.category == c } }
        XCTAssertEqual(covered.count, StarterLibrary.all.count)
    }

    // MARK: New designs

    func testNewDesignsAreSingleColumnAndGrouped() {
        for t in [ResumeTemplate.timeline, .spotlight, .concise, .executive] {
            XCTAssertFalse(t.isTwoColumn, t.displayName)
            XCTAssertFalse(t.supportsPhoto, t.displayName)
        }
        XCTAssertEqual(ResumeTemplate.timeline.category, .color)
        XCTAssertEqual(ResumeTemplate.spotlight.category, .color)
        XCTAssertEqual(ResumeTemplate.concise.category, .simple)
        XCTAssertEqual(ResumeTemplate.executive.category, .simple)
        XCTAssertEqual(ResumeTemplate.allCases.count, 14)
    }

    func testSkillsFirstMovesSkillsAheadOfExperience() {
        let document = ResumeDocument(resume: SampleResume.make())
        let normal = document.blocks(for: .classic).map(\.kind)
        let skillsFirst = document.blocks(for: .spotlight).map(\.kind)
        XCTAssertEqual(skillsFirst.prefix(2), [.summary, .skills])
        XCTAssertEqual(Set(normal), Set(skillsFirst))
        XCTAssertEqual(normal.count, skillsFirst.count)
        XCTAssertEqual(document.blocks(for: .modern).map(\.kind), document.blocks.map(\.kind))
    }

    func testConciseIsDenserThanClassic() {
        XCTAssertLessThan(ResumeTemplate.concise.spacingFactor, ResumeTemplate.classic.spacingFactor)
    }
}
