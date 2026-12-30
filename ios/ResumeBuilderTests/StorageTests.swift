import XCTest
@testable import ResumeBuilder

final class StorageTests: XCTestCase {

    override func setUp() {
        super.setUp()
        ExportFiles.clear()
    }

    override func tearDown() {
        ExportFiles.clear()
        super.tearDown()
    }

    func testFileNamesAreCleanedAndFallBack() {
        XCTAssertEqual(ExportFiles.url(name: "A/B:C?", ext: "pdf").lastPathComponent, "ABC.pdf")
        XCTAssertEqual(ExportFiles.url(name: "  ", ext: "json").lastPathComponent, "Resume.json")
        XCTAssertEqual(ExportFiles.url(name: "///", ext: "pdf", fallback: "Cover letter").lastPathComponent, "Cover letter.pdf")
    }

    func testSizeCountAndClear() throws {
        XCTAssertEqual(ExportFiles.count(), 0)
        try Data(count: 2048).write(to: ExportFiles.url(name: "one", ext: "pdf"))
        try Data(count: 1024).write(to: ExportFiles.url(name: "two", ext: "json"))
        XCTAssertEqual(ExportFiles.count(), 2)
        XCTAssertGreaterThanOrEqual(ExportFiles.size(), 3072)
        XCTAssertEqual(ExportFiles.clear(), 2)
        XCTAssertEqual(ExportFiles.count(), 0)
        XCTAssertEqual(ExportFiles.size(), 0)
    }

    func testPurgeOldKeepsRecentFiles() throws {
        let recent = ExportFiles.url(name: "recent", ext: "pdf")
        let old = ExportFiles.url(name: "old", ext: "pdf")
        try Data(count: 10).write(to: recent)
        try Data(count: 10).write(to: old)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-3 * 86_400)],
                                              ofItemAtPath: old.path)
        ExportFiles.purgeOld()
        XCTAssertTrue(FileManager.default.fileExists(atPath: recent.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: old.path))
    }

    func testByteTextForZero() {
        XCTAssertEqual(ByteText.string(0), "Zero KB")
        XCTAssertFalse(ByteText.string(5_000_000).isEmpty)
    }
}
