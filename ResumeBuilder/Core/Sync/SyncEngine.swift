import Foundation
import SwiftData
import SwiftUI

/// What is remembered between syncs, per account.
enum SyncState {
    private static func key(_ name: String, _ user: String) -> String { "sync.\(name).\(user)" }

    static func ledger(_ user: String) -> [String: SyncLedgerEntry] {
        guard let data = UserDefaults.standard.data(forKey: key("ledger", user)),
              let value = try? JSONDecoder().decode([String: SyncLedgerEntry].self, from: data) else { return [:] }
        return value
    }

    static func saveLedger(_ ledger: [String: SyncLedgerEntry], _ user: String) {
        if let data = try? JSONEncoder().encode(ledger) { UserDefaults.standard.set(data, forKey: key("ledger", user)) }
    }

    static func cursor(_ user: String) -> Int64 { Int64(UserDefaults.standard.string(forKey: key("cursor", user)) ?? "") ?? 0 }
    static func setCursor(_ value: Int64, _ user: String) { UserDefaults.standard.set(String(value), forKey: key("cursor", user)) }

    static func lastSync(_ user: String) -> Date? {
        let t = UserDefaults.standard.double(forKey: key("last", user))
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }
    static func setLastSync(_ date: Date, _ user: String) { UserDefaults.standard.set(date.timeIntervalSince1970, forKey: key("last", user)) }

    static func forget(_ user: String) {
        for name in ["ledger", "cursor", "last"] { UserDefaults.standard.removeObject(forKey: key(name, user)) }
    }
}

/// Keeps this device and the server in step. Pull what changed, apply it (newest write wins), then push
/// what changed here. Safe to run any time and as often as you like.
@MainActor
final class SyncEngine: ObservableObject {
    static let shared = SyncEngine()

    enum Status: Equatable {
        case idle
        case syncing
        case failed(String)
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var lastSync: Date?
    /// A gentle note when something was skipped, for example a document that is too large.
    @Published private(set) var note: String?
    /// How many documents differ from the server. Shown so you know when there is something to sync.
    @Published private(set) var pendingChanges = 0
    /// Goes up when a sync deleted or restructured something that a screen might be showing.
    /// The home view uses it to rebuild itself, so no screen is left pointing at a deleted item.
    @Published private(set) var contentRevision = 0

    private var context: ModelContext?
    private let account = AccountStore.shared
    private var observer: NSObjectProtocol?
    private var statusTask: Task<Void, Never>?

    private init() {}

    /// Sync only happens when the person asks for it: Sync now, or pull to refresh.
    func attach(_ context: ModelContext) {
        guard self.context == nil else { return }
        self.context = context
        refreshStatus()
        // Only the "waiting to sync" count follows your edits. Nothing is sent until you sync.
        observer = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.scheduleStatusRefresh() }
        }
    }

    private func scheduleStatusRefresh() {
        guard account.isSignedIn, status != .syncing else { return }
        statusTask?.cancel()
        statusTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            self?.refreshStatus()
        }
    }

    /// Reads what is saved about the signed in account: last sync time and the number of waiting changes.
    func refreshStatus() {
        guard let context, let user = account.user else { lastSync = nil; pendingChanges = 0; return }
        lastSync = SyncState.lastSync(user.id)
        if let index = try? SyncIndex(context: context) {
            pendingChanges = SyncLogic.plan(local: index.all(), ledger: SyncState.ledger(user.id),
                                            now: SyncLogic.millis(Date())).count
        }
    }

    func syncNow() async {
        guard let context, let user = account.user, status != .syncing else { return }
        status = .syncing
        note = nil
        do {
            try await run(userID: user.id, context: context)
            let now = Date()
            SyncState.setLastSync(now, user.id)
            lastSync = now
            status = .idle
        } catch is CancellationError {
            // The screen that asked went away (for example a pull to refresh was released). Nothing was lost.
            status = .idle
        } catch let error as URLError where error.code == .cancelled {
            status = .idle
        } catch {
            status = .failed(error.localizedDescription)
        }
        refreshStatus()
    }

    /// Clears what this device remembers about an account (used after deleting it).
    func forget(userID: String) {
        SyncState.forget(userID)
        lastSync = nil
        pendingChanges = 0
        status = .idle
    }

    // MARK: The run

    private struct Run {
        var ledger: [String: SyncLedgerEntry]
        var applied: [String: Int64] = [:]
        var removed: Set<String> = []
        var skipped = 0
        var structural = false
    }

    private func run(userID: String, context: ModelContext) async throws {
        var state = Run(ledger: SyncState.ledger(userID))
        let index = try SyncIndex(context: context)
        if let uuid = UUID(uuidString: userID) { normalizeProfile(index, to: uuid, context: context) }

        // 1. Pull. Start a few seconds early in case two writes landed out of order.
        let saved = SyncState.cursor(userID)
        var next = max(saved - 5_000_000, 0)
        var newest = saved
        while true {
            let page = try await pullPage(after: next)
            for change in page.changes { try handle(change, index: index, context: context, state: &state) }
            try context.save()
            next = page.cursor
            newest = max(newest, page.cursor)
            if !page.hasMore { break }
        }
        finish(&state, index: index)

        // 2. Push what changed here.
        let docs = index.all()
        let byKey = Dictionary(docs.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let plan = SyncLogic.plan(local: docs, ledger: state.ledger, now: SyncLogic.millis(Date()))

        var start = 0
        while start < plan.count {
            let batch = Array(plan[start..<min(start + 50, plan.count)])
            start += 50
            try await push(batch, byKey: byKey, index: index, context: context, state: &state)
        }
        try context.save()
        finish(&state, index: index)

        SyncState.saveLedger(state.ledger, userID)
        SyncState.setCursor(newest, userID)
        if state.structural { contentRevision += 1 }
        if state.skipped > 0 {
            note = state.skipped == 1 ? "1 item couldn't be synced." : "\(state.skipped) items couldn't be synced."
        }
    }

    /// Records what the device now holds for documents that were just applied or removed.
    private func finish(_ state: inout Run, index: SyncIndex) {
        for (key, stamp) in state.applied {
            let parts = key.split(separator: "/", maxSplits: 1).map(String.init)
            guard parts.count == 2, let c = SyncCollection(rawValue: parts[0]), let id = UUID(uuidString: parts[1]),
                  let doc = index.doc(c, id) else { continue }
            state.ledger[key] = SyncLedgerEntry(hash: doc.hash, stamp: stamp)
        }
        for key in state.removed { state.ledger[key] = nil }
        state.applied = [:]
        state.removed = []
    }

    /// There is one career profile per account, and its id is the account id, so every device agrees on it.
    private func normalizeProfile(_ index: SyncIndex, to userID: UUID, context: ModelContext) {
        let all = Array(index.profiles.values)
        guard !all.isEmpty else { return }
        let keeper = all.first { $0.id == userID }
            ?? all.filter { !SyncIndex.isBlank($0) }.max { $0.updatedAt < $1.updatedAt }
            ?? all[0]
        for p in all where p !== keeper { context.delete(p) }
        if keeper.id != userID { keeper.id = userID }
        index.profiles = [keeper.id: keeper]
        try? context.save()
    }

    // MARK: Network

    private struct Page {
        var changes: [IncomingChange]
        var cursor: Int64
        var hasMore: Bool
    }

    private func pullPage(after cursor: Int64) async throws -> Page {
        let (data, status) = try await account.authorized("GET", "v1/sync/pull?cursor=\(cursor)&limit=100")
        guard status == 200, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AccountStore.AccountError.message(Self.message(data, status))
        }
        let changes = (json["changes"] as? [[String: Any]] ?? []).compactMap(Self.incoming)
        return Page(changes: changes,
                    cursor: (json["cursor"] as? NSNumber)?.int64Value ?? cursor,
                    hasMore: json["hasMore"] as? Bool ?? false)
    }

    private func push(_ batch: [OutgoingChange], byKey: [String: LocalDoc], index: SyncIndex,
                      context: ModelContext, state: inout Run) async throws {
        let body: [String: Any] = ["changes": try batch.map(Self.wire)]
        let (data, status) = try await account.authorized("POST", "v1/sync/push", body: body)

        if status == 400, batch.count > 1 {
            // One bad document shouldn't block the rest. Send them one at a time.
            for change in batch { try await push([change], byKey: byKey, index: index, context: context, state: &state) }
            return
        }
        if status == 400 { state.skipped += 1; return }
        guard status == 200, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AccountStore.AccountError.message(Self.message(data, status))
        }

        let sent = Dictionary(batch.map { (SyncLogic.key($0.collection, $0.id), $0) }, uniquingKeysWith: { first, _ in first })
        for item in json["accepted"] as? [[String: Any]] ?? [] {
            guard let c = item["collection"] as? String, let s = item["id"] as? String, let id = UUID(uuidString: s) else { continue }
            let key = SyncLogic.key(c, id)
            guard let change = sent[key] else { continue }
            if change.deleted { state.ledger[key] = nil }
            else if let doc = byKey[key] { state.ledger[key] = SyncLedgerEntry(hash: doc.hash, stamp: change.stamp) }
        }
        // Conflicts hold a newer copy from another device. It wins.
        for item in json["conflicts"] as? [[String: Any]] ?? [] {
            if item["error"] != nil { state.skipped += 1; continue }
            if let change = Self.incoming(item) { try handle(change, index: index, context: context, state: &state) }
        }
    }

    private static func wire(_ change: OutgoingChange) throws -> [String: Any] {
        var out: [String: Any] = [
            "collection": change.collection,
            "id": change.id.uuidString.lowercased(),
            "updatedAt": change.stamp
        ]
        if change.deleted { out["deleted"] = true }
        else if let data = change.data { out["data"] = try JSONSerialization.jsonObject(with: data) }
        return out
    }

    private static func incoming(_ item: [String: Any]) -> IncomingChange? {
        guard let c = item["collection"] as? String, SyncCollection(rawValue: c) != nil,
              let s = item["id"] as? String, let id = UUID(uuidString: s),
              let stamp = (item["updatedAt"] as? NSNumber)?.int64Value else { return nil }
        let deleted = item["deleted"] as? Bool ?? false
        var data: Data?
        if !deleted, let object = item["data"], JSONSerialization.isValidJSONObject(object) {
            data = try? JSONSerialization.data(withJSONObject: object)
        }
        if !deleted && data == nil { return nil }
        return IncomingChange(collection: c, id: id, stamp: stamp, deleted: deleted, data: data)
    }

    private static func message(_ data: Data, _ status: Int) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let text = json["error"] as? String, !text.isEmpty { return text }
        return "Sync failed (\(status))."
    }

    // MARK: Applying remote changes

    private func handle(_ change: IncomingChange, index: SyncIndex, context: ModelContext, state: inout Run) throws {
        guard let collection = SyncCollection(rawValue: change.collection) else { return }
        let key = change.key
        let entry = state.ledger[key]
        let local = index.doc(collection, change.id).map { (stamp: $0.comparisonStamp(entry: entry), hash: $0.hash) }

        switch SyncLogic.action(for: change, local: local, entry: entry) {
        case .ignore:
            if change.deleted, local == nil { state.ledger[key] = nil }
        case .keepLocal:
            // Make the next push newer than the deletion, so the edited document comes back everywhere.
            state.ledger[key] = SyncLedgerEntry(hash: entry?.hash ?? "", stamp: max(entry?.stamp ?? 0, change.stamp))
        case .delete:
            remove(collection, change.id, index: index, context: context)
            state.structural = true
            state.removed.insert(key)
            state.applied[key] = nil
        case .apply:
            guard let data = change.data else { return }
            do {
                if try apply(collection, id: change.id, data: data, stamp: change.stamp, index: index, context: context) {
                    state.structural = true
                }
                state.applied[key] = change.stamp
                state.removed.remove(key)
            } catch {
                state.skipped += 1
            }
        }
    }

    /// Applies one document. Returns true when it replaced or removed objects that a screen might be showing.
    @discardableResult
    private func apply(_ c: SyncCollection, id: UUID, data: Data, stamp: Int64, index: SyncIndex, context: ModelContext) throws -> Bool {
        let when = SyncLogic.date(millis: stamp)
        switch c {
        case .resume:
            let dto = try SyncCodec.decode(ResumeDTO.self, from: data)
            let fresh = ResumeSchema.makeResume(from: dto)
            let newSections = fresh.sections
            fresh.sections = []   // the sections may move to the real resume, so the scratch one lets go of them
            if let r = index.resumes[id] {
                var replaced = false
                if !Self.updateInPlace(r, from: dto) {
                    // The shape changed (sections or items added or removed), so swap them wholesale.
                    for s in r.sections {
                        Array(s.items).forEach { context.delete($0) }
                        context.delete(s)
                    }
                    for s in newSections {
                        s.items.forEach { context.insert($0) }
                        context.insert(s)
                    }
                    r.sections = newSections
                    replaced = true
                }
                r.title = dto.title
                r.person = dto.person
                r.layoutMode = fresh.layoutMode
                r.blocks = dto.blocks
                let t = fresh.theme
                r.theme.templateRaw = t.templateRaw
                r.theme.accentHex = t.accentHex
                r.theme.bodySize = t.bodySize
                r.theme.marginPt = t.marginPt
                r.theme.spacingScale = t.spacingScale
                r.theme.pageFormatRaw = t.pageFormatRaw
                r.theme.useGradient = t.useGradient
                // A synced copy without a photo (too large to send) never removes the one on this device.
                if let photo = dto.photo { r.photoData = photo }
                r.updatedAt = when
                return replaced
            } else {
                fresh.id = id
                fresh.updatedAt = when
                context.insert(fresh.theme)
                for s in newSections {
                    s.items.forEach { context.insert($0) }
                    context.insert(s)
                }
                fresh.sections = newSections
                context.insert(fresh)
                index.resumes[id] = fresh
                return false
            }

        case .coverLetter:
            let d = try SyncCodec.decode(CoverLetterDTO.self, from: data)
            let l = index.coverLetters[id] ?? CoverLetter(id: id)
            l.title = d.title; l.companyName = d.companyName; l.role = d.role; l.hiringManager = d.hiringManager
            l.jobDescription = d.jobDescription; l.body = d.body; l.toneRaw = d.toneRaw; l.styleRaw = d.styleRaw
            l.accentHex = d.accentHex; l.pageFormatRaw = d.pageFormatRaw; l.resumeID = d.resumeID
            l.sender = d.sender; l.date = d.date; l.createdAt = d.createdAt; l.updatedAt = when
            if index.coverLetters[id] == nil { context.insert(l); index.coverLetters[id] = l }

        case .application:
            let d = try SyncCodec.decode(ApplicationDTO.self, from: data)
            let a = index.applications[id] ?? JobApplication(id: id)
            a.company = d.company; a.role = d.role; a.statusRaw = d.statusRaw; a.appliedDate = d.appliedDate
            a.jobURL = d.jobURL; a.location = d.location; a.salary = d.salary; a.notes = d.notes
            a.jobDescription = d.jobDescription; a.resumeID = d.resumeID; a.resumeTitle = d.resumeTitle
            a.rounds = d.rounds; a.createdAt = d.createdAt; a.updatedAt = when
            if index.applications[id] == nil { context.insert(a); index.applications[id] = a }

        case .careerProfile:
            let d = try SyncCodec.decode(CareerProfileDTO.self, from: data)
            let p = index.profiles[id] ?? CareerProfile(id: id)
            p.person = d.person; p.summary = d.summary; p.createdAt = d.createdAt; p.updatedAt = when
            if index.profiles[id] == nil { context.insert(p); index.profiles[id] = p }

        case .careerItem:
            let d = try SyncCodec.decode(CareerItemDTO.self, from: data)
            let i = index.items[id] ?? CareerItem(id: id, kind: .job)
            i.kindRaw = d.kindRaw; i.organization = d.organization; i.title = d.title; i.location = d.location
            i.startDate = d.startDate; i.endDate = d.endDate; i.createdAt = d.createdAt; i.updatedAt = when
            if index.items[id] == nil { context.insert(i); index.items[id] = i }

        case .achievement:
            let d = try SyncCodec.decode(AchievementDTO.self, from: data)
            let a = index.achievements[id] ?? Achievement(id: id, text: d.text)
            a.text = d.text; a.tags = d.tags; a.itemID = d.itemID; a.sourceRaw = d.sourceRaw
            a.isPinned = d.isPinned; a.createdAt = d.createdAt; a.updatedAt = when
            if index.achievements[id] == nil { context.insert(a); index.achievements[id] = a }

        case .careerSkill:
            let d = try SyncCodec.decode(CareerSkillDTO.self, from: data)
            let s = index.skills[id] ?? CareerSkill(id: id, name: d.name)
            s.name = d.name; s.group = d.group; s.updatedAt = when
            if index.skills[id] == nil { context.insert(s); index.skills[id] = s }
        }
        return false
    }

    /// Updates an existing resume's text when its shape (sections and items) is unchanged, so open screens keep working.
    private static func updateInPlace(_ r: Resume, from dto: ResumeDTO) -> Bool {
        let sections = r.orderedSections
        guard sections.count == dto.sections.count else { return false }
        for (s, d) in zip(sections, dto.sections) where s.orderedItems.count != d.items.count { return false }
        for (s, d) in zip(sections, dto.sections) {
            s.kind = SectionKind(rawValue: d.kind) ?? .custom
            s.title = d.title
            s.isVisible = d.isVisible
            for (item, di) in zip(s.orderedItems, d.items) {
                item.headline = di.headline
                item.subheadline = di.subheadline
                item.startDate = di.startDate
                item.endDate = di.endDate
                item.location = di.location
                item.bullets = di.bullets
            }
        }
        return true
    }

    private func remove(_ c: SyncCollection, _ id: UUID, index: SyncIndex, context: ModelContext) {
        switch c {
        case .resume:
            guard let r = index.resumes.removeValue(forKey: id) else { return }
            let theme = r.theme
            for s in r.sections {
                Array(s.items).forEach { context.delete($0) }
                context.delete(s)
            }
            context.delete(r)
            context.delete(theme)
        case .coverLetter: if let x = index.coverLetters.removeValue(forKey: id) { context.delete(x) }
        case .application: if let x = index.applications.removeValue(forKey: id) { context.delete(x) }
        case .careerProfile: if let x = index.profiles.removeValue(forKey: id) { context.delete(x) }
        case .careerItem: if let x = index.items.removeValue(forKey: id) { context.delete(x) }
        case .achievement: if let x = index.achievements.removeValue(forKey: id) { context.delete(x) }
        case .careerSkill: if let x = index.skills.removeValue(forKey: id) { context.delete(x) }
        }
    }
}

extension View {
    /// Pull down to sync with your other devices. Does nothing when signed out.
    func syncRefreshable() -> some View {
        refreshable { await SyncEngine.shared.syncNow() }
    }
}
