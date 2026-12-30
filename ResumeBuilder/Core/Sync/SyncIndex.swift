import Foundation
import SwiftData

/// Everything stored on this device that can sync, loaded once per sync run.
/// It turns models into documents (and back is handled by `SyncEngine`).
@MainActor
final class SyncIndex {
    var resumes: [UUID: Resume] = [:]
    var coverLetters: [UUID: CoverLetter] = [:]
    var applications: [UUID: JobApplication] = [:]
    var profiles: [UUID: CareerProfile] = [:]
    var items: [UUID: CareerItem] = [:]
    var achievements: [UUID: Achievement] = [:]
    var skills: [UUID: CareerSkill] = [:]

    init(context: ModelContext) throws {
        for x in try context.fetch(FetchDescriptor<Resume>()) { resumes[x.id] = x }
        for x in try context.fetch(FetchDescriptor<CoverLetter>()) { coverLetters[x.id] = x }
        for x in try context.fetch(FetchDescriptor<JobApplication>()) { applications[x.id] = x }
        for x in try context.fetch(FetchDescriptor<CareerProfile>()) { profiles[x.id] = x }
        for x in try context.fetch(FetchDescriptor<CareerItem>()) { items[x.id] = x }
        for x in try context.fetch(FetchDescriptor<Achievement>()) { achievements[x.id] = x }
        for x in try context.fetch(FetchDescriptor<CareerSkill>()) { skills[x.id] = x }
    }

    func all() -> [LocalDoc] {
        var docs: [LocalDoc] = []
        for c in SyncCollection.allCases {
            for id in ids(of: c) { if let d = doc(c, id) { docs.append(d) } }
        }
        return docs
    }

    private func ids(of c: SyncCollection) -> [UUID] {
        switch c {
        case .resume: return Array(resumes.keys)
        case .coverLetter: return Array(coverLetters.keys)
        case .application: return Array(applications.keys)
        case .careerProfile: return Array(profiles.keys)
        case .careerItem: return Array(items.keys)
        case .achievement: return Array(achievements.keys)
        case .careerSkill: return Array(skills.keys)
        }
    }

    /// One model as a document, or nil if it doesn't exist here or can't be encoded.
    func doc(_ c: SyncCollection, _ id: UUID) -> LocalDoc? {
        do {
            switch c {
            case .resume:
                guard let r = resumes[id] else { return nil }
                var dto = ResumeSchema.dto(from: r)
                var data = try SyncCodec.encode(dto)
                if data.count > SyncCodec.maxDocumentBytes {
                    dto.photo = nil
                    data = try SyncCodec.encode(dto)
                }
                return make(c, id, r.updatedAt, data)

            case .coverLetter:
                guard let l = coverLetters[id] else { return nil }
                let dto = CoverLetterDTO(id: l.id, title: l.title, companyName: l.companyName, role: l.role,
                                         hiringManager: l.hiringManager, jobDescription: l.jobDescription, body: l.body,
                                         toneRaw: l.toneRaw, styleRaw: l.styleRaw, accentHex: l.accentHex,
                                         pageFormatRaw: l.pageFormatRaw, resumeID: l.resumeID, sender: l.sender,
                                         date: l.date, createdAt: l.createdAt, updatedAt: l.updatedAt)
                return make(c, id, l.updatedAt, try SyncCodec.encode(dto))

            case .application:
                guard let a = applications[id] else { return nil }
                let dto = ApplicationDTO(id: a.id, company: a.company, role: a.role, statusRaw: a.statusRaw,
                                         appliedDate: a.appliedDate, jobURL: a.jobURL, location: a.location,
                                         salary: a.salary, notes: a.notes, jobDescription: a.jobDescription,
                                         resumeID: a.resumeID, resumeTitle: a.resumeTitle, rounds: a.rounds,
                                         createdAt: a.createdAt, updatedAt: a.updatedAt)
                return make(c, id, a.updatedAt, try SyncCodec.encode(dto))

            case .careerProfile:
                guard let p = profiles[id] else { return nil }
                let dto = CareerProfileDTO(id: p.id, person: p.person, summary: p.summary,
                                           createdAt: p.createdAt, updatedAt: p.updatedAt)
                // An empty profile is only a placeholder. It must never overwrite a real one on another device.
                let blank = Self.isBlank(p)
                return make(c, id, blank ? .distantPast : p.updatedAt, try SyncCodec.encode(dto), pushable: !blank)

            case .careerItem:
                guard let i = items[id] else { return nil }
                let dto = CareerItemDTO(id: i.id, kindRaw: i.kindRaw, organization: i.organization, title: i.title,
                                        location: i.location, startDate: i.startDate, endDate: i.endDate,
                                        createdAt: i.createdAt, updatedAt: i.updatedAt)
                return make(c, id, i.updatedAt, try SyncCodec.encode(dto))

            case .achievement:
                guard let a = achievements[id] else { return nil }
                // Half-typed, empty achievements aren't worth syncing.
                let empty = a.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                let dto = AchievementDTO(id: a.id, text: a.text, tags: a.tags, itemID: a.itemID, sourceRaw: a.sourceRaw,
                                         isPinned: a.isPinned, createdAt: a.createdAt, updatedAt: a.updatedAt)
                return make(c, id, a.updatedAt, try SyncCodec.encode(dto), pushable: !empty)

            case .careerSkill:
                guard let s = skills[id] else { return nil }
                let dto = CareerSkillDTO(id: s.id, name: s.name, group: s.group, updatedAt: s.updatedAt)
                return make(c, id, s.updatedAt, try SyncCodec.encode(dto))
            }
        } catch {
            return nil
        }
    }

    static func isBlank(_ p: CareerProfile) -> Bool {
        let person = p.person
        return [person.fullName, person.headline, person.email, person.phone, person.location, p.summary]
            .allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } && person.links.isEmpty
    }

    private func make(_ c: SyncCollection, _ id: UUID, _ updatedAt: Date, _ data: Data, pushable: Bool = true) -> LocalDoc {
        LocalDoc(collection: c.rawValue, id: id,
                 stamp: updatedAt == .distantPast ? 0 : SyncLogic.millis(updatedAt),
                 hash: SyncLogic.hash(data), data: data, pushable: pushable)
    }
}
