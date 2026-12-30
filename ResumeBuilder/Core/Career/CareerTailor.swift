import Foundation

// MARK: - Plain copies of the profile, so the matching logic doesn't depend on SwiftData

struct CareerItemSnapshot {
    let id: UUID
    let kind: CareerItemKind
    let organization: String
    let title: String
    let location: String
    let start: Date?
    let end: Date?

    init(_ item: CareerItem) {
        id = item.id; kind = item.kind; organization = item.organization; title = item.title
        location = item.location; start = item.startDate; end = item.endDate
    }

    init(id: UUID = UUID(), kind: CareerItemKind, organization: String, title: String,
         location: String = "", start: Date? = nil, end: Date? = nil) {
        self.id = id; self.kind = kind; self.organization = organization; self.title = title
        self.location = location; self.start = start; self.end = end
    }
}

struct AchievementSnapshot {
    let id: UUID
    let text: String
    let tags: [String]
    let itemID: UUID?
    let isPinned: Bool
    let createdAt: Date

    init(_ a: Achievement) {
        id = a.id; text = a.text; tags = a.tags; itemID = a.itemID; isPinned = a.isPinned; createdAt = a.createdAt
    }

    init(id: UUID = UUID(), text: String, tags: [String] = [], itemID: UUID? = nil,
         isPinned: Bool = false, createdAt: Date = Date()) {
        self.id = id; self.text = text; self.tags = tags; self.itemID = itemID
        self.isPinned = isPinned; self.createdAt = createdAt
    }
}

struct SkillSnapshot {
    let name: String
    let group: String
    init(_ s: CareerSkill) { name = s.name; group = s.group }
    init(name: String, group: String = "Skills") { self.name = name; self.group = group }
}

struct CareerSnapshot {
    var person: Person
    var summary: String
    var items: [CareerItemSnapshot]
    var achievements: [AchievementSnapshot]
    var skills: [SkillSnapshot]

    var isEmpty: Bool { items.isEmpty && achievements.isEmpty && skills.isEmpty }
}

// MARK: - Keywords

struct Keyword: Hashable {
    /// Lowercased and reduced so "services" matches "service".
    let stem: String
    /// How it appeared in the text, for showing to the person.
    let display: String
}

enum KeywordExtractor {
    private static let shortAllowed: Set<String> = ["ai", "ui", "ux", "qa", "hr", "ml", "go", "c#", "c++", "bi", "ci", "cd", "r"]

    private static let stop: Set<String> = [
        "the", "and", "for", "with", "you", "your", "our", "are", "will", "this", "that", "from", "have", "has", "was",
        "were", "not", "but", "can", "all", "any", "who", "what", "when", "where", "why", "how", "their", "they", "them",
        "its", "into", "out", "per", "such", "than", "then", "also", "both", "each", "other", "more", "most", "some",
        "able", "ability", "about", "across", "after", "among", "being", "between", "through", "within", "without",
        "etc", "including", "include", "includes", "plus", "using", "use", "used", "well", "very", "new", "own",
        "work", "works", "working", "worked", "role", "roles", "job", "jobs", "team", "teams", "company", "companies",
        "experience", "experienced", "years", "year", "skills", "skill", "strong", "good", "great", "excellent", "required",
        "requirements", "requirement", "preferred", "responsibilities", "responsibility", "looking", "seeking", "join",
        "help", "helps", "make", "makes", "ensure", "ensuring", "provide", "provides", "support", "supports", "should",
        "must", "may", "would", "could", "like", "within", "etc", "day", "time", "full", "part", "position", "candidate",
        "candidates", "opportunity", "benefits", "salary", "apply", "application", "equal", "employer", "employment",
        "qualifications", "qualification", "knowledge", "understanding", "familiarity", "proven", "demonstrated",
        "highly", "passionate", "motivated", "environment", "business", "people", "high", "level", "based", "related",
        "relevant", "least", "minimum", "degree", "bachelor", "master", "equivalent", "field", "one", "two", "three",
        "many", "multiple", "various", "key", "main", "next", "just", "get", "while", "over", "under", "both", "see"
    ]

    /// Lowercased words worth matching on. Keeps tech terms such as c++, c#, node.js and e-commerce.
    static func tokens(_ text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "[A-Za-z][A-Za-z0-9+#]*(?:[.\\-][A-Za-z0-9+#]+)*") else { return [] }
        let ns = text as NSString
        var out: [String] = []
        regex.enumerateMatches(in: text, range: NSRange(location: 0, length: ns.length)) { match, _, _ in
            guard let r = match?.range else { return }
            let word = ns.substring(with: r).lowercased()
            if word.count >= 3 || shortAllowed.contains(word) { out.append(word) }
        }
        return out
    }

    static func stem(_ word: String) -> String {
        let w = word.lowercased()
        if w.count > 4, w.hasSuffix("ies") { return String(w.dropLast(3)) + "y" }
        if w.count > 4, w.hasSuffix("s"), !w.hasSuffix("ss"), !w.hasSuffix("us"), !w.hasSuffix("is") {
            return String(w.dropLast())
        }
        return w
    }

    /// The set of stems in a text, used to see what a resume covers.
    static func stems(in text: String) -> Set<String> {
        Set(tokens(text).filter { !stop.contains($0) }.map(stem))
    }

    /// The most repeated meaningful words in a job description, most important first.
    static func topKeywords(_ text: String, limit: Int = 30) -> [Keyword] {
        var counts: [String: Int] = [:]
        var firstSeen: [String: (order: Int, display: String)] = [:]
        for (index, token) in tokens(text).enumerated() where !stop.contains(token) {
            let s = stem(token)
            counts[s, default: 0] += 1
            if firstSeen[s] == nil { firstSeen[s] = (index, token) }
        }
        let ranked = counts.keys.sorted { a, b in
            if counts[a]! != counts[b]! { return counts[a]! > counts[b]! }
            return firstSeen[a]!.order < firstSeen[b]!.order
        }
        return ranked.prefix(limit).map { Keyword(stem: $0, display: firstSeen[$0]!.display) }
    }
}

// MARK: - Tailoring

struct TailorOptions {
    var targetTitle = ""
    var jobDescription = ""
    var bulletsPerRole = 4
}

/// What a tailored resume will contain. Built only from what is in the profile. Nothing is invented.
struct TailorPlan {
    struct Entry {
        let item: CareerItemSnapshot
        let bullets: [String]
    }

    var person: Person
    var summary: String
    var skillGroups: [(name: String, skills: [String])]
    var jobs: [Entry]
    var education: [Entry]
    var certifications: [Entry]
    var projects: [Entry]
    var highlights: [String]

    var keywords: [Keyword]
    var matched: [Keyword]
    var missing: [Keyword]
    /// Percent of the job's key terms that appear in this resume.
    var coverage: Int
    /// The same measure for your whole profile, to show what a longer resume could cover.
    var profileCoverage: Int

    var includedAchievements: Int
    var totalAchievements: Int
}

enum CareerTailor {

    static func plan(from career: CareerSnapshot, options: TailorOptions) -> TailorPlan {
        let keywords = KeywordExtractor.topKeywords(options.jobDescription)
        let weights = keywordWeights(options.jobDescription, keywords: keywords)

        func score(_ a: AchievementSnapshot) -> Double {
            var total = 0.0
            for stem in KeywordExtractor.stems(in: a.text) { total += weights[stem] ?? 0 }
            for tag in a.tags { total += (weights[KeywordExtractor.stem(tag)] ?? 0) * 1.5 }
            if a.isPinned { total += 2 }
            return total + a.createdAt.timeIntervalSince1970 / 1e13   // newer wins a tie
        }

        let byItem = Dictionary(grouping: career.achievements.filter { $0.itemID != nil }, by: { $0.itemID! })
        let limit = max(1, options.bulletsPerRole)
        var included = 0

        func entries(_ kind: CareerItemKind) -> [TailorPlan.Entry] {
            let items = career.items.filter { $0.kind == kind }.sorted(by: newestFirst)
            return items.map { item in
                let ranked = (byItem[item.id] ?? []).sorted { score($0) > score($1) }
                let chosen = Array(ranked.prefix(limit))
                included += chosen.count
                return TailorPlan.Entry(item: item, bullets: chosen.map { clean($0.text) }.filter { !$0.isEmpty })
            }
        }

        let jobs = entries(.job)
        let education = entries(.education)
        let certifications = entries(.certification)
        let projects = entries(.project)

        let general = career.achievements.filter { $0.itemID == nil }.sorted { score($0) > score($1) }
        let highlights = Array(general.prefix(3))
        included += highlights.count

        let skillGroups = groupedSkills(career.skills, keywordStems: Set(keywords.map(\.stem)))

        var person = career.person
        let target = options.targetTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !target.isEmpty { person.headline = target }

        var plan = TailorPlan(
            person: person, summary: career.summary.trimmingCharacters(in: .whitespacesAndNewlines),
            skillGroups: skillGroups, jobs: jobs, education: education, certifications: certifications,
            projects: projects, highlights: highlights.map { clean($0.text) },
            keywords: keywords, matched: [], missing: [], coverage: 0, profileCoverage: 0,
            includedAchievements: included, totalAchievements: career.achievements.count)

        let resumeStems = KeywordExtractor.stems(in: plan.allText)
        let profileStems = KeywordExtractor.stems(in: career.allText)
        plan.matched = keywords.filter { resumeStems.contains($0.stem) }
        plan.missing = keywords.filter { !resumeStems.contains($0.stem) }
        plan.coverage = percent(plan.matched.count, of: keywords.count)
        plan.profileCoverage = percent(keywords.filter { profileStems.contains($0.stem) }.count, of: keywords.count)
        return plan
    }

    // MARK: Helpers

    private static func percent(_ part: Int, of whole: Int) -> Int {
        whole == 0 ? 0 : Int((Double(part) / Double(whole) * 100).rounded())
    }

    private static func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func newestFirst(_ a: CareerItemSnapshot, _ b: CareerItemSnapshot) -> Bool {
        switch (a.start, b.start) {
        case let (x?, y?): return x > y
        case (_?, nil): return true
        case (nil, _?): return false
        default: return a.title < b.title
        }
    }

    /// More repeated words in the job description count for more.
    private static func keywordWeights(_ text: String, keywords: [Keyword]) -> [String: Double] {
        guard !keywords.isEmpty else { return [:] }
        var counts: [String: Int] = [:]
        for token in KeywordExtractor.tokens(text) { counts[KeywordExtractor.stem(token), default: 0] += 1 }
        let top = Double(max(1, keywords.map { counts[$0.stem] ?? 1 }.max() ?? 1))
        var weights: [String: Double] = [:]
        for k in keywords { weights[k.stem] = 1 + Double(counts[k.stem] ?? 1) / top }
        return weights
    }

    /// Skills grouped as entered. Skills the job mentions come first, and the groups with them lead.
    private static func groupedSkills(_ skills: [SkillSnapshot], keywordStems: Set<String>) -> [(name: String, skills: [String])] {
        func relevant(_ s: SkillSnapshot) -> Bool {
            !KeywordExtractor.stems(in: s.name).isDisjoint(with: keywordStems)
        }
        var order: [String] = []
        var groups: [String: [SkillSnapshot]] = [:]
        for s in skills {
            let group = s.group.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = group.isEmpty ? "Skills" : group
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(s)
        }
        let built = order.map { name -> (name: String, skills: [String], hits: Int) in
            let all = groups[name] ?? []
            let sorted = all.enumerated().sorted { a, b in
                let ra = relevant(a.element), rb = relevant(b.element)
                return ra != rb ? ra : a.offset < b.offset
            }.map(\.element)
            return (name, sorted.map(\.name), all.filter(relevant).count)
        }
        let ordered = keywordStems.isEmpty ? built : built.enumerated().sorted { a, b in
            a.element.hits != b.element.hits ? a.element.hits > b.element.hits : a.offset < b.offset
        }.map(\.element)
        return ordered.map { (name: $0.name, skills: $0.skills) }
    }

    // MARK: Building a resume

    /// An un-inserted resume made from a plan. The caller inserts it into a context.
    static func makeResume(from plan: TailorPlan, title: String) -> Resume {
        var sections: [SectionModel] = []

        if !plan.summary.isEmpty {
            sections.append(SectionModel(kind: .summary, title: "Summary", items: [ItemModel(headline: plan.summary)]))
        }
        if !plan.skillGroups.isEmpty {
            let items = plan.skillGroups.map { ItemModel(headline: $0.name, bullets: [$0.skills.joined(separator: ", ")]) }
            sections.append(SectionModel(kind: .skills, title: "Skills", items: items))
        }

        func experienceItems(_ entries: [TailorPlan.Entry]) -> [ItemModel] {
            entries.map { e in
                ItemModel(headline: e.item.organization.isEmpty ? e.item.title : e.item.organization,
                          subheadline: e.item.organization.isEmpty ? nil : nonEmpty(e.item.title),
                          startDate: e.item.start, endDate: e.item.end, bullets: e.bullets,
                          location: nonEmpty(e.item.location))
            }
        }

        if !plan.jobs.isEmpty {
            sections.append(SectionModel(kind: .experience, title: "Experience", items: experienceItems(plan.jobs)))
        }
        if !plan.projects.isEmpty {
            sections.append(SectionModel(kind: .projects, title: "Projects", items: plan.projects.map { e in
                ItemModel(headline: e.item.title, subheadline: nonEmpty(e.item.organization),
                          startDate: e.item.start, endDate: e.item.end, bullets: e.bullets)
            }))
        }
        if !plan.education.isEmpty {
            sections.append(SectionModel(kind: .education, title: "Education", items: experienceItems(plan.education)))
        }
        if !plan.certifications.isEmpty {
            sections.append(SectionModel(kind: .achievements, title: "Certifications", items: plan.certifications.map { e in
                ItemModel(headline: e.item.title, subheadline: nonEmpty(e.item.organization))
            }))
        }
        if !plan.highlights.isEmpty {
            sections.append(SectionModel(kind: .achievements, title: "Highlights", items: [ItemModel(headline: "", bullets: plan.highlights)]))
        }

        let resume = Resume(title: title, person: plan.person, sections: sections,
                            theme: ThemeModel.default, layoutMode: .structured)
        resume.renumber()
        return resume
    }

    private static func nonEmpty(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

private extension TailorPlan {
    var allText: String {
        var parts: [String] = [person.headline, summary]
        parts += skillGroups.flatMap { $0.skills }
        for entry in jobs + education + certifications + projects {
            parts.append(entry.item.title)
            parts.append(entry.item.organization)
            parts += entry.bullets
        }
        parts += highlights
        return parts.joined(separator: "\n")
    }
}

private extension CareerSnapshot {
    var allText: String {
        var parts: [String] = [person.headline, summary]
        parts += skills.map(\.name)
        parts += items.flatMap { [$0.title, $0.organization] }
        parts += achievements.flatMap { [$0.text] + $0.tags }
        return parts.joined(separator: "\n")
    }
}
