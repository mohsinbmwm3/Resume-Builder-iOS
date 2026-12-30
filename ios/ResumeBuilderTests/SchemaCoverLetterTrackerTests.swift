import XCTest
import PDFKit
import SwiftData
@testable import ResumeBuilder

@MainActor
final class SchemaCoverLetterTrackerTests: XCTestCase {

    // MARK: Schema

    func testRoundTripKeepsContentOrderAndTheme() throws {
        let original = SampleResume.make()
        original.theme.template = .sidebar
        original.theme.accentHex = "#1565C0"
        original.theme.bodySize = 12

        let data = try ResumeSchema.encode([original])
        let restored = try ResumeSchema.decode(data)

        XCTAssertEqual(restored.count, 1)
        let copy = restored[0]
        XCTAssertNotEqual(copy.id, original.id, "imports get fresh ids")
        XCTAssertEqual(copy.title, original.title)
        XCTAssertEqual(copy.person, original.person)
        XCTAssertEqual(copy.orderedSections.map(\.kind), original.orderedSections.map(\.kind))
        XCTAssertEqual(copy.orderedSections.map(\.title), original.orderedSections.map(\.title))
        XCTAssertEqual(copy.theme.template, .sidebar)
        XCTAssertEqual(copy.theme.accentHex, "#1565C0")
        XCTAssertEqual(copy.theme.bodySize, 12)

        let a = original.orderedSections.flatMap { $0.orderedItems.map(\.headline) }
        let b = copy.orderedSections.flatMap { $0.orderedItems.map(\.headline) }
        XCTAssertEqual(a, b)
        XCTAssertEqual(ResumeDocument(resume: copy).fingerprint, ResumeDocument(resume: original).fingerprint)
    }

    func testPhotoSurvivesRoundTrip() throws {
        let original = SampleResume.make()
        original.photoData = Data([1, 2, 3, 4])
        let copy = try ResumeSchema.decode(ResumeSchema.encode([original]))[0]
        XCTAssertEqual(copy.photoData, Data([1, 2, 3, 4]))
    }

    func testRejectsGarbageAndNewerVersions() throws {
        XCTAssertThrowsError(try ResumeSchema.decode(Data("not json".utf8)))
        let newer = #"{"schemaVersion": 99, "resumes": []}"#
        XCTAssertThrowsError(try ResumeSchema.decode(Data(newer.utf8))) { error in
            guard case ResumeSchemaError.newerVersion(99) = error else { return XCTFail("\(error)") }
        }
        let empty = #"{"schemaVersion": 1, "resumes": []}"#
        XCTAssertThrowsError(try ResumeSchema.decode(Data(empty.utf8)))
    }

    func testImportClampsOutOfRangeFormatting() throws {
        var dto = ResumeSchema.dto(from: SampleResume.make())
        dto.theme.bodySize = 99
        dto.theme.marginPt = 1
        dto.theme.template = "doesNotExist"
        let resume = ResumeSchema.makeResume(from: dto)
        XCTAssertEqual(resume.theme.bodySize, 13)
        XCTAssertEqual(resume.theme.marginPt, 24)
        XCTAssertEqual(resume.theme.template, .classic)
    }

    // MARK: Cover letters

    func testTidyRemovesGreetingAndSignOff() {
        let raw = "Dear Hiring Manager,\n\nFirst paragraph.\n\nSecond paragraph.\n\nSincerely,\nJordan Rivera"
        XCTAssertEqual(CoverLetterText.tidy(raw), "First paragraph.\n\nSecond paragraph.")
    }

    func testTidyJoinsWrappedLines() {
        XCTAssertEqual(CoverLetterText.tidy("One line\nwrapped here.\n\nNext."), "One line wrapped here.\n\nNext.")
    }

    func testFallbackDraftNamesCompanyAndRole() {
        let snapshot = ResumeSnapshot(resume: SampleResume.make())
        let text = CoverLetterText.fallbackDraft(resume: snapshot, company: "Acme", role: "iOS Engineer", tone: .friendly)
        XCTAssertTrue(text.contains("Acme"))
        XCTAssertTrue(text.contains("iOS Engineer"))
        XCTAssertEqual(text.components(separatedBy: "\n\n").count, 3)
    }

    func testStyleMatchesResumeTemplate() {
        XCTAssertEqual(CoverLetterStyle.matching(.sidebar), .modern)
        XCTAssertEqual(CoverLetterStyle.matching(.modern), .executive)
        XCTAssertEqual(CoverLetterStyle.matching(.classic), .classic)
    }

    func testApplyCopiesSenderAndColor() {
        let resume = SampleResume.make()
        resume.theme.template = .banner
        resume.theme.accentHex = "#00897B"
        let letter = CoverLetter()
        letter.apply(resume: resume)
        XCTAssertEqual(letter.sender, resume.person)
        XCTAssertEqual(letter.accentHex, "#00897B")
        XCTAssertEqual(letter.style, .modern)
        XCTAssertEqual(letter.resumeID, resume.id)
    }

    func testCoverLetterPDFRendersEveryStyle() throws {
        let letter = CoverLetter(companyName: "Acme", role: "Engineer", body: "Hello there.\n\nSecond paragraph.")
        letter.sender = Person(fullName: "Jordan Rivera", headline: "", email: "j@example.com", phone: "", location: "Austin, TX", links: [])
        for style in CoverLetterStyle.allCases {
            letter.style = style
            let doc = try XCTUnwrap(PDFDocument(data: CoverLetterPDF.makeData(letter)))
            XCTAssertEqual(doc.pageCount, 1, style.rawValue)
            XCTAssertTrue(doc.string?.contains("Dear Hiring Manager") ?? false)
        }
    }

    func testLongLetterFlowsOntoMorePages() throws {
        let paragraph = String(repeating: "This sentence is part of a very long cover letter. ", count: 40)
        let letter = CoverLetter(body: Array(repeating: paragraph, count: 6).joined(separator: "\n\n"))
        let doc = try XCTUnwrap(PDFDocument(data: CoverLetterPDF.makeData(letter)))
        XCTAssertGreaterThan(doc.pageCount, 1)
    }

    // MARK: Tracker

    func testMovingToAppliedStampsTheDate() {
        let app = JobApplication(company: "Acme")
        XCTAssertNil(app.appliedDate)
        app.status = .applied
        XCTAssertNotNil(app.appliedDate)
        let stamped = app.appliedDate
        app.status = .interviewing
        XCTAssertEqual(app.appliedDate, stamped, "other moves don't change it")
    }

    func testNextInterviewIsTheSoonestFutureOne() {
        let app = JobApplication()
        let now = Date()
        app.rounds = [
            InterviewRound(name: "Past", date: now.addingTimeInterval(-3600)),
            InterviewRound(name: "Later", date: now.addingTimeInterval(86_400 * 5)),
            InterviewRound(name: "Soon", date: now.addingTimeInterval(86_400)),
            InterviewRound(name: "Unscheduled", date: nil)
        ]
        XCTAssertEqual(app.nextInterview?.name, "Soon")
    }

    func testBlankApplicationHasReadableTitle() {
        XCTAssertEqual(JobApplication().displayCompany, "New application")
    }

    func testApplicationPersistsInMemoryStore() throws {
        let container = try ModelContainerForTests.make()
        let app = JobApplication(company: "Acme", role: "Engineer", status: .applied)
        app.rounds = [InterviewRound(name: "Phone screen", date: nil, notes: "Went well")]
        container.mainContext.insert(app)
        try container.mainContext.save()
        let fetched = try container.mainContext.fetch(FetchDescriptor<JobApplication>())
        XCTAssertEqual(fetched.first?.rounds.first?.notes, "Went well")
    }
}
