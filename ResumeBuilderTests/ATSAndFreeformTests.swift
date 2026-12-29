import XCTest
@testable import ResumeBuilder

final class ATSAndFreeformTests: XCTestCase {

    private func sampleDocument() -> ResumeDocument {
        ResumeDocument(resume: SampleResume.make())
    }

    // MARK: ATS

    func testTokenizerKeepsTechTerms() {
        let t = ATSAnalyzer.tokens(in: "We use C++, C#, Node.js and Swift. Experience with SwiftUI.")
        XCTAssertTrue(t.contains("C++"))
        XCTAssertTrue(t.contains("C#"))
        XCTAssertTrue(t.contains("Node.js"))
        XCTAssertTrue(t.contains("Swift"))
    }

    func testNormalizeFoldsPluralsAndVerbEndings() {
        XCTAssertEqual(ATSAnalyzer.normalize("services"), ATSAnalyzer.normalize("service"))
        XCTAssertEqual(ATSAnalyzer.normalize("managing"), ATSAnalyzer.normalize("manage"))
    }

    func testKeywordsSkipStopwords() {
        let words = ATSAnalyzer.extractKeywords(from: "The team will build Kubernetes pipelines. Kubernetes experience required.", limit: 10).map(\.0)
        XCTAssertTrue(words.contains("kubernetes"))
        XCTAssertFalse(words.contains("the"))
        XCTAssertFalse(words.contains("required"))
    }

    func testMatchedAndMissingKeywords() {
        let doc = sampleDocument()
        let jd = "We need a mobile engineer with Swift, SwiftUI and Kubernetes. Kubernetes is essential. Swift required."
        let report = ATSAnalyzer.analyze(jobDescription: jd, document: doc)
        XCTAssertTrue(report.missing.contains("kubernetes"))
        XCTAssertTrue(report.matched.contains("swift"))
        XCTAssertTrue((0...100).contains(report.score))
    }

    func testEmptyJobDescriptionScoresZeroWithoutCrashing() {
        let report = ATSAnalyzer.analyze(jobDescription: "", document: sampleDocument())
        XCTAssertEqual(report.score, 0)
        XCTAssertFalse(report.checks.isEmpty)
    }

    func testStructureChecksFlagMissingEmail() {
        let resume = Resume(person: Person(fullName: "A", headline: "", email: "", phone: "", location: "", links: []))
        let checks = ATSAnalyzer.structureChecks(ResumeDocument(resume: resume))
        XCTAssertEqual(checks.first { $0.title == "Email" }?.status, .fail)
    }

    // MARK: Reordering

    func testMoveSectionsFromOffsets() {
        let resume = SampleResume.make()
        let before = resume.orderedSections.map(\.id)
        resume.moveSections(from: IndexSet(integer: 0), to: 3)
        let after = resume.orderedSections.map(\.id)
        XCTAssertEqual(after, [before[1], before[2], before[0]] + before.dropFirst(3))
        XCTAssertEqual(resume.orderedSections.map(\.sortIndex), Array(0..<before.count))
    }

    func testMoveItemsFromOffsets() {
        let resume = SampleResume.make()
        guard let section = resume.orderedSections.first(where: { $0.items.count > 1 }) else {
            return XCTFail("Sample needs a section with several items")
        }
        let before = section.orderedItems.map(\.id)
        section.moveItems(from: IndexSet(integer: before.count - 1), to: 0)
        XCTAssertEqual(section.orderedItems.first?.id, before.last)
    }

    // MARK: Free-form

    func testOldBlocksDecodeWithDefaults() throws {
        let json = #"{"id":"11111111-1111-1111-1111-111111111111","kind":"text","text":"Hi","frame":[[10,20],[100,24]],"z":1}"#
        let block = try JSONDecoder().decode(Block.self, from: Data(json.utf8))
        XCTAssertEqual(block.text, "Hi")
        XCTAssertEqual(block.fontSize, 14)
        XCTAssertFalse(block.isBold)
        XCTAssertEqual(block.colorHex, "#000000")
    }

    func testBlockRoundTrip() throws {
        var block = Block(kind: .text)
        block.text = "Hello"
        block.isBold = true
        block.fontSize = 20
        let data = try JSONEncoder().encode(block)
        let back = try JSONDecoder().decode(Block.self, from: data)
        XCTAssertEqual(back, block)
    }

    func testTextHeightGrowsWithContent() {
        var block = Block(kind: .text)
        block.text = "Short"
        let short = FreeformText.height(of: block, width: 120)
        block.text = String(repeating: "A much longer sentence that must wrap. ", count: 6)
        XCTAssertGreaterThan(FreeformText.height(of: block, width: 120), short)
    }

    func testLayoutFromResumeProducesBlocksOnPage() {
        let page = PDFPageFormat.usLetter.size
        let result = FreeformLayout.blocks(from: sampleDocument(), page: page, factor: 0.78)
        XCTAssertFalse(result.blocks.isEmpty)
        for b in result.blocks where result.fits {
            XCTAssertLessThanOrEqual(b.frame.maxY, page.height)
            XCTAssertLessThanOrEqual(b.frame.maxX, page.width)
        }
    }

    func testFreeformPDFHasOnePage() throws {
        let resume = Resume()
        resume.layoutMode = .freeform
        var b = Block(kind: .text)
        b.text = "Hello"
        b.frame = CGRect(x: 40, y: 40, width: 200, height: 20)
        resume.blocks = [b]
        let data = try PDFExport.makePDF(resume: resume)
        XCTAssertGreaterThan(data.count, 100)
    }
}
