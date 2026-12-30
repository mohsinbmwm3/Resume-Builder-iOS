import Foundation
import SwiftData

/// Turns a finished resume into career profile entries, so nobody has to type their history twice.
/// Running it again on the same resume adds nothing new.
enum CareerImporter {

    struct Result: Equatable {
        var items = 0
        var achievements = 0
        var skills = 0
        var filledDetails = false

        var isEmpty: Bool { items == 0 && achievements == 0 && skills == 0 && !filledDetails }

        var message: String {
            if isEmpty { return "Everything in that resume is already in your profile." }
            var parts: [String] = []
            if items > 0 { parts.append("\(items) \(items == 1 ? "entry" : "entries")") }
            if achievements > 0 { parts.append("\(achievements) \(achievements == 1 ? "achievement" : "achievements")") }
            if skills > 0 { parts.append("\(skills) \(skills == 1 ? "skill" : "skills")") }
            if filledDetails { parts.append("your contact details and summary") }
            return "Added " + parts.joined(separator: ", ") + "."
        }
    }

    /// Lowercase letters and digits only, so tiny differences in spacing or punctuation don't create duplicates.
    static func key(_ text: String) -> String {
        String(text.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }

    private static func itemKey(_ kind: CareerItemKind, _ org: String, _ title: String, _ start: Date?) -> String {
        let year = start.map { Calendar(identifier: .gregorian).component(.year, from: $0) } ?? 0
        return "\(kind.rawValue)|\(key(org))|\(key(title))|\(year)"
    }

    @MainActor
    @discardableResult
    static func importResume(_ resume: Resume, into context: ModelContext) -> Result {
        var result = Result()
        let profile = CareerStore.profile(in: context)

        // Details and summary only fill gaps, never overwrite what you already wrote.
        let p = resume.person
        func fill(_ current: inout String, _ new: String) {
            if current.trimmingCharacters(in: .whitespaces).isEmpty,
               !new.trimmingCharacters(in: .whitespaces).isEmpty { current = new; result.filledDetails = true }
        }
        var person = profile.person
        fill(&person.fullName, p.fullName); fill(&person.headline, p.headline)
        fill(&person.email, p.email); fill(&person.phone, p.phone); fill(&person.location, p.location)
        if person.links.isEmpty, !p.links.isEmpty { person.links = p.links; result.filledDetails = true }
        profile.person = person

        var existingItems: [String: CareerItem] = [:]
        for item in (try? context.fetch(FetchDescriptor<CareerItem>())) ?? [] {
            let k = itemKey(item.kind, item.organization, item.title, item.startDate)
            if existingItems[k] == nil { existingItems[k] = item }
        }
        var knownAchievements = Set(((try? context.fetch(FetchDescriptor<Achievement>())) ?? []).map { key($0.text) })
        var knownSkills = Set(((try? context.fetch(FetchDescriptor<CareerSkill>())) ?? []).map { key($0.name) })

        func addAchievement(_ text: String, itemID: UUID?) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, knownAchievements.insert(key(trimmed)).inserted else { return }
            context.insert(Achievement(text: trimmed, itemID: itemID, source: .imported))
            result.achievements += 1
        }

        func addItem(_ kind: CareerItemKind, org: String, title: String, location: String,
                     start: Date?, end: Date?, bullets: [String]) {
            let k = itemKey(kind, org, title, start)
            let item: CareerItem
            if let found = existingItems[k] {
                item = found
            } else {
                item = CareerItem(kind: kind, organization: org, title: title, location: location, startDate: start, endDate: end)
                context.insert(item)
                existingItems[k] = item
                result.items += 1
            }
            for bullet in bullets { addAchievement(bullet, itemID: item.id) }
        }

        for section in resume.orderedSections {
            let items = section.orderedItems
            switch section.kind {
            case .summary:
                if let first = items.first {
                    let text = (first.bullets.isEmpty ? first.headline : first.bullets.joined(separator: "\n\n"))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if profile.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !text.isEmpty {
                        profile.summary = text
                        result.filledDetails = true
                    }
                }

            case .experience:
                for i in items where !(i.headline.isEmpty && (i.subheadline ?? "").isEmpty) {
                    addItem(.job, org: i.headline, title: i.subheadline ?? "", location: i.resolvedLocation ?? "",
                            start: i.startDate, end: i.endDate, bullets: i.bullets)
                }

            case .education:
                for i in items where !i.headline.isEmpty {
                    addItem(.education, org: i.headline, title: i.subheadline ?? "", location: i.resolvedLocation ?? "",
                            start: i.startDate, end: i.endDate, bullets: [])
                }

            case .projects:
                for i in items where !i.headline.isEmpty {
                    addItem(.project, org: i.subheadline ?? "", title: i.headline, location: "",
                            start: i.startDate, end: i.endDate, bullets: i.bullets)
                }

            case .achievements:
                for i in items where !i.headline.isEmpty {
                    addItem(.certification, org: i.subheadline ?? "", title: i.headline, location: "",
                            start: i.startDate, end: nil, bullets: [])
                }

            case .skills:
                for group in items {
                    let name = group.headline.trimmingCharacters(in: .whitespacesAndNewlines)
                    for line in group.bullets {
                        for part in splitSkills(line) where knownSkills.insert(key(part)).inserted {
                            context.insert(CareerSkill(name: part, group: name.isEmpty ? "Skills" : name))
                            result.skills += 1
                        }
                    }
                }

            case .custom:
                break
            }
        }

        if !result.isEmpty { profile.updatedAt = Date() }
        try? context.save()
        return result
    }

    /// "Swift, SwiftUI • Combine; Core Data" becomes four skills. Text after a colon is kept as the skill list.
    static func splitSkills(_ line: String) -> [String] {
        var text = line
        if let colon = text.firstIndex(of: ":"), text.distance(from: text.startIndex, to: colon) < 24 {
            text = String(text[text.index(after: colon)...])
        }
        let separators = CharacterSet(charactersIn: ",;•|\n")
        return text.components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.count <= 60 }
    }
}
