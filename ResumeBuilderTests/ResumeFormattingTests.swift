import XCTest
import PDFKit
@testable import ResumeBuilder

final class ResumeFormattingTests: XCTestCase {

    private func date(_ year: Int, _ month: Int) -> Date {
        var c = DateComponents()
        c.year = year
        c.month = month
        c.day = 15
        c.hour = 12
        return Calendar(identifier: .gregorian).date(from: c)!
    }

    // MARK: Dates

    func testRangeWithStartAndEnd() {
        XCTAssertEqual(ResumeDateFormatter.range(start: date(2010, 8), end: date(2014, 5)), "Aug 2010–May 2014")
    }

    func testOpenEndedRangeReadsPresent() {
        XCTAssertEqual(ResumeDateFormatter.range(start: date(2022, 1), end: nil), "Jan 2022–Present")
    }

    func testEndOnlyShowsSingleDate() {
        XCTAssertEqual(ResumeDateFormatter.range(start: nil, end: date(2014, 5)), "May 2014")
    }

    func testNoDatesIsNil() {
        XCTAssertNil(ResumeDateFormatter.range(start: nil, end: nil))
    }

    // MARK: Colors

    func testHexRoundTrip() {
        XCTAssertEqual(UIColor(hex: "#0A84FF").hexString, "#0A84FF")
        XCTAssertEqual(UIColor(hex: "1F2937").hexString, "#1F2937")
    }

    func testBadHexFallsBackToDefaultAccent() {
        XCTAssertEqual(UIColor(hex: "nope").hexString, "#0A84FF")
    }

    // MARK: Ordering

    func testSectionsComeBackInSortIndexOrder() {
        let a = SectionModel(kind: .summary, title: "A")
        let b = SectionModel(kind: .skills, title: "B")
        let c = SectionModel(kind: .experience, title: "C")
        a.sortIndex = 2; b.sortIndex = 0; c.sortIndex = 1
        let resume = Resume(sections: [a, b, c])

        XCTAssertEqual(resume.orderedSections.map(\.title), ["B", "C", "A"])
    }

    func testLegacyZeroIndexesKeepArrayOrder() {
        let resume = Resume(sections: [
            SectionModel(kind: .summary, title: "First"),
            SectionModel(kind: .skills, title: "Second"),
            SectionModel(kind: .experience, title: "Third")
        ])
        XCTAssertEqual(resume.orderedSections.map(\.title), ["First", "Second", "Third"])
    }

    func testMoveSectionSwapsNeighbours() {
        let resume = Resume(sections: [
            SectionModel(kind: .summary, title: "A"),
            SectionModel(kind: .skills, title: "B"),
            SectionModel(kind: .experience, title: "C")
        ])
        resume.renumber()
        resume.moveSection(resume.orderedSections[2], by: -1)

        XCTAssertEqual(resume.orderedSections.map(\.title), ["A", "C", "B"])
    }

    func testMoveSectionStopsAtEdges() {
        let resume = Resume(sections: [
            SectionModel(kind: .summary, title: "A"),
            SectionModel(kind: .skills, title: "B")
        ])
        resume.renumber()
        resume.moveSection(resume.orderedSections[0], by: -1)

        XCTAssertEqual(resume.orderedSections.map(\.title), ["A", "B"])
    }

    func testInsertItemAfterAnchor() {
        let first = ItemModel(headline: "one")
        let last = ItemModel(headline: "three")
        let section = SectionModel(kind: .experience, title: "Exp", items: [first, last])
        section.renumberItems()

        let new = ItemModel(headline: "two")
        section.items.append(new)
        section.insertItem(new, after: first)

        XCTAssertEqual(section.orderedItems.map(\.headline), ["one", "two", "three"])
    }

    // MARK: Templates

    func testEveryTemplateRendersAtLeastOnePage() {
        let resume = SampleResume.make()
        let document = ResumeDocument(resume: resume)

        for template in ResumeTemplate.allCases {
            var style = ResumeStyle(theme: resume.theme)
            style.template = template
            let data = PDFExport.makeData(document: document, style: style, title: "Test")
            let pages = PDFDocument(data: data)?.pageCount ?? 0
            XCTAssertGreaterThanOrEqual(pages, 1, "\(template.displayName) produced no pages")
        }
    }

    func testEveryTemplateRendersOnA4() {
        let resume = SampleResume.make()
        let document = ResumeDocument(resume: resume)

        for template in ResumeTemplate.allCases {
            var style = ResumeStyle(theme: resume.theme)
            style.template = template
            style.pageFormat = .a4
            let data = PDFExport.makeData(document: document, style: style, title: "Test")
            XCTAssertNotNil(PDFDocument(data: data), "\(template.displayName) on A4")
        }
    }

    func testSidebarKindsAreSkillsEducationAchievements() {
        XCTAssertTrue(SectionKind.skills.isSidebarKind)
        XCTAssertTrue(SectionKind.education.isSidebarKind)
        XCTAssertTrue(SectionKind.achievements.isSidebarKind)
        XCTAssertFalse(SectionKind.experience.isSidebarKind)
        XCTAssertFalse(SectionKind.summary.isSidebarKind)
    }

    func testTwoColumnTemplates() {
        let twoColumn = Set(ResumeTemplate.allCases.filter { $0.isTwoColumn })
        XCTAssertEqual(twoColumn, [.sidebar, .ribbon, .profile, .elegant])
    }

    func testEveryTemplateBelongsToExactlyOneGroup() {
        let color = ResumeTemplate.colorTemplates
        let simple = ResumeTemplate.simpleTemplates
        XCTAssertEqual(color.count + simple.count, ResumeTemplate.allCases.count)
        XCTAssertTrue(Set(color).isDisjoint(with: Set(simple)))
        XCTAssertTrue(color.contains(.sidebar))
        XCTAssertTrue(simple.contains(.classic))
    }

    func testOnlyColorTemplatesSupportColorAndGradients() {
        for template in ResumeTemplate.allCases {
            XCTAssertEqual(template.supportsColor, template.category == .color)
            if template.usesFill { XCTAssertTrue(template.supportsColor, "\(template.displayName) has a fill but no color") }
        }
    }

    func testPhotoTemplates() {
        let withPhoto = Set(ResumeTemplate.allCases.filter { $0.supportsPhoto })
        XCTAssertEqual(withPhoto, [.sidebar, .ribbon, .profile])
    }

    func testBlackAndWhiteSignatureIgnoresAccent() {
        var a = ResumeStyle.fallback
        var b = ResumeStyle.fallback
        a.template = .classic; b.template = .classic
        a.accent = UIColor(hex: "#FF0000")
        b.accent = UIColor(hex: "#00FF00")
        XCTAssertEqual(a.signature, b.signature)

        a.template = .sidebar; b.template = .sidebar
        XCTAssertNotEqual(a.signature, b.signature)
    }

    func testGradientToggleChangesColorTemplateSignature() {
        var style = ResumeStyle.fallback
        style.template = .profile
        style.useGradient = true
        let withGradient = style.signature
        style.useGradient = false
        XCTAssertNotEqual(withGradient, style.signature)
    }

    func testLightAccentIsDarkenedForWhiteText() {
        let yellow = UIColor(hex: "#FFD60A")
        XCTAssertGreaterThan(yellow.luminance, 0.5)
        XCTAssertLessThanOrEqual(yellow.readableDark(maxLuminance: 0.22).luminance, 0.22)
    }

    func testGradientHasTwoStopsAndSolidHasEqualStops() {
        var style = ResumeStyle.fallback
        style.template = .sidebar
        style.useGradient = true
        XCTAssertEqual(style.fillColors.count, 2)
        XCTAssertNotEqual(style.fillColors[0].hexString, style.fillColors[1].hexString)

        style.useGradient = false
        XCTAssertEqual(style.fillColors[0].hexString, style.fillColors[1].hexString)
    }

    // MARK: Photo

    func testPhotoIsCroppedToSquare() throws {
        let size = CGSize(width: 1200, height: 800)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let source = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }

        let data = try XCTUnwrap(PhotoImport.prepare(source))
        let result = try XCTUnwrap(UIImage(data: data))
        XCTAssertEqual(result.size.width, result.size.height, accuracy: 0.5)
        XCTAssertLessThanOrEqual(result.size.width, PhotoImport.side + 0.5)
    }

    func testPhotoChangesTheFingerprint() {
        let resume = SampleResume.make()
        let withPhoto = ResumeDocument(resume: resume).fingerprint
        resume.photoData = nil
        XCTAssertNotEqual(withPhoto, ResumeDocument(resume: resume).fingerprint)
    }

    func testPhotoTemplatesRenderWithAndWithoutAPhoto() {
        let resume = SampleResume.make()
        for template in ResumeTemplate.allCases where template.supportsPhoto {
            var style = ResumeStyle(theme: resume.theme)
            style.template = template

            resume.photoData = PhotoImport.placeholderPortrait()
            let withPhoto = PDFExport.makeData(document: ResumeDocument(resume: resume), style: style, title: "T")
            XCTAssertNotNil(PDFDocument(data: withPhoto), "\(template.displayName) with photo")

            resume.photoData = nil
            let without = PDFExport.makeData(document: ResumeDocument(resume: resume), style: style, title: "T")
            XCTAssertNotNil(PDFDocument(data: without), "\(template.displayName) without photo")
        }
    }

    func testFingerprintChangesWhenContentChanges() {
        let resume = SampleResume.make()
        let before = ResumeDocument(resume: resume).fingerprint
        resume.person.fullName = "Someone Else"
        let after = ResumeDocument(resume: resume).fingerprint
        XCTAssertNotEqual(before, after)
    }

    func testStyleSignatureChangesWithTemplate() {
        var a = ResumeStyle.fallback
        var b = ResumeStyle.fallback
        a.template = .classic
        b.template = .sidebar
        XCTAssertNotEqual(a.signature, b.signature)
    }

    // MARK: Style

    func testStyleClampsOutOfRangeValues() {
        let style = ResumeStyle(template: .classic, accentHex: "#000000",
                                bodySize: 99, margin: 0, spacing: 9, pageFormat: .a4)
        XCTAssertEqual(style.bodySize, 13)
        XCTAssertEqual(style.margin, 24)
        XCTAssertEqual(style.spacing, 1.6, accuracy: 0.0001)
    }

    func testCompactTemplateTightensSpacing() {
        let classic = ResumeStyle(template: .classic, accentHex: "#000000", bodySize: 11, margin: 48, spacing: 1, pageFormat: .usLetter)
        let compact = ResumeStyle(template: .compact, accentHex: "#000000", bodySize: 11, margin: 48, spacing: 1, pageFormat: .usLetter)
        XCTAssertLessThan(compact.gap(10), classic.gap(10))
    }

    func testContentWidthFollowsPageAndMargin() {
        let style = ResumeStyle(template: .classic, accentHex: "#000000", bodySize: 11, margin: 48, spacing: 1, pageFormat: .a4)
        XCTAssertEqual(style.contentWidth, 595 - 96, accuracy: 0.0001)
    }
}
