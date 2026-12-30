import XCTest
@testable import ResumeBuilder

final class SyncLogicTests: XCTestCase {
    private let id = UUID()

    private func doc(_ hash: String, stamp: Int64 = 1000, placeholder: Bool = false) -> LocalDoc {
        LocalDoc(collection: "resume", id: id, stamp: stamp, hash: hash, data: Data("{}".utf8), placeholder: placeholder)
    }
    private func change(stamp: Int64, deleted: Bool = false) -> IncomingChange {
        IncomingChange(collection: "resume", id: id, stamp: stamp, deleted: deleted, data: deleted ? nil : Data("{}".utf8))
    }
    private var key: String { SyncLogic.key("resume", id) }

    // MARK: What to push

    func testNewDocumentIsPushedWithItsOwnStamp() {
        let plan = SyncLogic.plan(local: [doc("a")], ledger: [:], now: 5000)
        XCTAssertEqual(plan.count, 1)
        XCTAssertEqual(plan[0].stamp, 1000)
        XCTAssertFalse(plan[0].deleted)
    }

    func testUnchangedDocumentIsNotPushed() {
        let ledger = [key: SyncLedgerEntry(hash: "a", stamp: 1000)]
        XCTAssertTrue(SyncLogic.plan(local: [doc("a")], ledger: ledger, now: 5000).isEmpty)
    }

    func testEditWithoutATimestampBumpUsesNow() {
        let ledger = [key: SyncLedgerEntry(hash: "a", stamp: 1000)]
        let plan = SyncLogic.plan(local: [doc("b", stamp: 1000)], ledger: ledger, now: 5000)
        XCTAssertEqual(plan[0].stamp, 5000)
    }

    func testStampAlwaysMovesForward() {
        let ledger = [key: SyncLedgerEntry(hash: "a", stamp: 9000)]
        let plan = SyncLogic.plan(local: [doc("b", stamp: 1000)], ledger: ledger, now: 5000)
        XCTAssertEqual(plan[0].stamp, 9001)
    }

    func testMissingDocumentBecomesATombstone() {
        let ledger = [key: SyncLedgerEntry(hash: "a", stamp: 1000)]
        let plan = SyncLogic.plan(local: [], ledger: ledger, now: 5000)
        XCTAssertEqual(plan.count, 1)
        XCTAssertTrue(plan[0].deleted)
        XCTAssertEqual(plan[0].id, id)
        XCTAssertEqual(plan[0].stamp, 5000)
    }

    func testPlaceholderThatWasNeverSyncedIsNotPushedAndNotTombstoned() {
        XCTAssertTrue(SyncLogic.plan(local: [doc("b", placeholder: true)], ledger: [:], now: 5000).isEmpty)
    }

    func testPlaceholderThatWasSyncedBeforeIsPushedSoClearingItSyncs() {
        let ledger = [key: SyncLedgerEntry(hash: "a", stamp: 1000)]
        let plan = SyncLogic.plan(local: [doc("b", placeholder: true)], ledger: ledger, now: 5000)
        XCTAssertEqual(plan.count, 1)
        XCTAssertFalse(plan[0].deleted)
    }

    func testUnsyncedPlaceholderNeverBeatsServerData() {
        let d = doc("b", stamp: 9000, placeholder: true)
        XCTAssertEqual(d.comparisonStamp(entry: nil), 0)
        XCTAssertEqual(d.comparisonStamp(entry: SyncLedgerEntry(hash: "a", stamp: 1)), 9000)
        XCTAssertEqual(SyncLogic.action(for: change(stamp: 100), local: (stamp: d.comparisonStamp(entry: nil), hash: "b"), entry: nil), .apply)
    }

    // MARK: What to do with changes from the server

    func testNewerRemoteIsApplied() {
        XCTAssertEqual(SyncLogic.action(for: change(stamp: 2000), local: (stamp: 1000, hash: "a"), entry: nil), .apply)
    }

    func testOlderRemoteIsIgnored() {
        XCTAssertEqual(SyncLogic.action(for: change(stamp: 500), local: (stamp: 1000, hash: "a"), entry: nil), .ignore)
    }

    func testRemoteForUnknownDocumentIsApplied() {
        XCTAssertEqual(SyncLogic.action(for: change(stamp: 500), local: nil, entry: nil), .apply)
    }

    func testOwnChangeComingBackIsIgnored() {
        let entry = SyncLedgerEntry(hash: "a", stamp: 2000)
        XCTAssertEqual(SyncLogic.action(for: change(stamp: 2000), local: (stamp: 1000, hash: "a"), entry: entry), .ignore)
    }

    func testLocallyDeletedDocumentIsNotBroughtBack() {
        let entry = SyncLedgerEntry(hash: "a", stamp: 1000)
        XCTAssertEqual(SyncLogic.action(for: change(stamp: 2000), local: nil, entry: entry), .ignore)
    }

    func testRemoteDeleteRemovesUntouchedDocument() {
        let entry = SyncLedgerEntry(hash: "a", stamp: 1000)
        XCTAssertEqual(SyncLogic.action(for: change(stamp: 2000, deleted: true), local: (stamp: 1000, hash: "a"), entry: entry), .delete)
    }

    func testUnsentEditsAlwaysBeatARemoteDelete() {
        let entry = SyncLedgerEntry(hash: "a", stamp: 1000)
        // Even if the delete is stamped later than the edit, the typed text is kept.
        XCTAssertEqual(SyncLogic.action(for: change(stamp: 9000, deleted: true), local: (stamp: 3000, hash: "edited"), entry: entry), .keepLocal)
        XCTAssertEqual(SyncLogic.action(for: change(stamp: 2000, deleted: true), local: (stamp: 3000, hash: "edited"), entry: nil), .keepLocal)
    }

    func testKeptDocumentIsPushedNewerThanTheDeletion() {
        // After keepLocal the engine records the deletion's stamp, so the next push must beat it.
        let ledger = [key: SyncLedgerEntry(hash: "a", stamp: 9000)]
        let plan = SyncLogic.plan(local: [doc("edited", stamp: 3000)], ledger: ledger, now: 5000)
        XCTAssertEqual(plan[0].stamp, 9001)
        XCTAssertFalse(plan[0].deleted)
    }

    func testRemoteDeleteOfUnknownDocumentIsIgnored() {
        XCTAssertEqual(SyncLogic.action(for: change(stamp: 2000, deleted: true), local: nil, entry: nil), .ignore)
    }

    // MARK: Hashing and encoding

    func testSameContentGivesSameHash() throws {
        let a = CareerSkillDTO(id: id, name: "Swift", group: "Languages", updatedAt: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(SyncLogic.hash(try SyncCodec.encode(a)), SyncLogic.hash(try SyncCodec.encode(a)))
        var b = a
        b.name = "Go"
        XCTAssertNotEqual(SyncLogic.hash(try SyncCodec.encode(a)), SyncLogic.hash(try SyncCodec.encode(b)))
    }

    func testDTORoundTrip() throws {
        let a = AchievementDTO(id: id, text: "Cut load time by 30%", tags: ["perf"], itemID: nil, sourceRaw: "journal",
                               isPinned: true, createdAt: Date(timeIntervalSince1970: 1_700_000_000), updatedAt: Date(timeIntervalSince1970: 1_800_000_000))
        let back = try SyncCodec.decode(AchievementDTO.self, from: try SyncCodec.encode(a))
        XCTAssertEqual(back.text, a.text)
        XCTAssertEqual(back.tags, a.tags)
        XCTAssertTrue(back.isPinned)
    }

    func testMillisRoundTrip() {
        let d = Date(timeIntervalSince1970: 1_800_000_000.123)
        XCTAssertEqual(SyncLogic.millis(SyncLogic.date(millis: SyncLogic.millis(d))), SyncLogic.millis(d))
    }
}
