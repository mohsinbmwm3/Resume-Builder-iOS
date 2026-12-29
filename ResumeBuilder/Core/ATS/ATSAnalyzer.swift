import Foundation

/// Compares a resume against a job description, on-device. It looks for the keywords the
/// posting repeats and checks whether the resume uses them. It's a guide, not a real ATS.
struct ATSReport {
    struct Check: Identifiable {
        enum Status { case pass, warn, fail }
        let id = UUID()
        let status: Status
        let title: String
        let detail: String
    }

    /// 0...100. Share of the job description's weighted keywords found in the resume.
    let score: Int
    let matched: [String]
    let missing: [String]
    let checks: [Check]
}

enum ATSAnalyzer {

    static func analyze(jobDescription: String, document: ResumeDocument) -> ATSReport {
        let keywords = extractKeywords(from: jobDescription, limit: 30)
        let resumeTokens = Set(tokens(in: resumeText(document)).map(normalize))

        var matched: [String] = []
        var missing: [String] = []
        var matchedWeight = 0
        var totalWeight = 0
        for (word, weight) in keywords {
            totalWeight += weight
            if resumeTokens.contains(normalize(word)) {
                matched.append(word)
                matchedWeight += weight
            } else {
                missing.append(word)
            }
        }

        let score = totalWeight == 0 ? 0 : Int((Double(matchedWeight) / Double(totalWeight) * 100).rounded())
        return ATSReport(score: score, matched: matched, missing: missing, checks: structureChecks(document))
    }

    // MARK: - Keywords

    /// Most frequent meaningful words in the posting, with their counts as weights.
    static func extractKeywords(from text: String, limit: Int) -> [(String, Int)] {
        var counts: [String: Int] = [:]
        var display: [String: String] = [:]
        for token in tokens(in: text) {
            let lower = token.lowercased()
            guard isMeaningful(lower) else { continue }
            let key = normalize(lower)
            counts[key, default: 0] += 1
            if display[key] == nil { display[key] = lower }
        }
        return counts
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(limit)
            .compactMap { key, count in display[key].map { ($0, min(count, 5)) } }
    }

    /// Splits on anything that isn't a letter or digit, but keeps `+ # .` inside words
    /// so "c++", "c#" and "node.js" survive.
    static func tokens(in text: String) -> [String] {
        var out: [String] = []
        var current = ""
        func flush() {
            var t = current
            // Dots and apostrophes at the edges are punctuation; "+" and "#" belong to the word.
            while let f = t.first, f == "." || f == "'" { t.removeFirst() }
            while let l = t.last, l == "." || l == "'" { t.removeLast() }
            if !t.isEmpty { out.append(t) }
            current = ""
        }
        for ch in text {
            if ch.isLetter || ch.isNumber || ch == "+" || ch == "#" || ch == "." || ch == "'" {
                current.append(ch)
            } else {
                flush()
            }
        }
        flush()
        return out
    }

    /// Light plural/verb-ending folding so "services" matches "service" and "managing" matches "manage".
    static func normalize(_ word: String) -> String {
        var w = word.lowercased()
        if w.count > 5, w.hasSuffix("ing") { w.removeLast(3) }
        else if w.count > 4, w.hasSuffix("ed") { w.removeLast(2) }
        else if w.count > 4, w.hasSuffix("es") { w.removeLast(2) }
        else if w.count > 3, w.hasSuffix("s"), !w.hasSuffix("ss") { w.removeLast() }
        if w.count > 3, w.hasSuffix("e") { w.removeLast() }
        return w
    }

    private static func isMeaningful(_ word: String) -> Bool {
        if word.count < 2 { return false }
        if word.allSatisfy(\.isNumber) { return false }
        if word.count == 2 && !word.contains(where: { "+#.".contains($0) }) && !["ai", "ml", "qa", "ui", "ux", "go", "c#", "hr", "ci", "cd"].contains(word) { return false }
        return !stopwords.contains(word)
    }

    private static let stopwords: Set<String> = [
        "the", "and", "for", "with", "you", "your", "our", "are", "will", "that", "this", "have", "has", "from",
        "all", "any", "can", "not", "but", "who", "what", "when", "where", "why", "how", "their", "they", "them",
        "was", "were", "been", "being", "into", "out", "about", "also", "more", "most", "such", "than", "then",
        "etc", "per", "via", "within", "across", "able", "ability", "including", "include", "includes", "must",
        "should", "would", "could", "may", "might", "each", "other", "others", "both", "well", "new", "use", "using",
        "used", "work", "working", "works", "team", "teams", "role", "job", "company", "position", "candidate",
        "candidates", "looking", "join", "help", "build", "strong", "good", "great", "excellent", "plus", "least",
        "year", "years", "experience", "experienced", "required", "requirements", "preferred", "responsibilities",
        "qualifications", "skills", "skill", "knowledge", "understanding", "employer", "equal", "opportunity",
        "benefits", "salary", "apply", "application", "location", "remote", "full", "time", "part", "day", "days",
        "while", "these", "those", "its", "it's", "we", "us", "is", "as", "at", "be", "by", "do", "if", "in", "of",
        "on", "or", "so", "to", "an", "a", "i", "me", "my", "he", "she", "his", "her", "own", "over", "under",
        "high", "make", "ensure", "provide", "support", "related", "relevant", "various", "key", "like", "one",
        "two", "three", "among", "between", "through", "after", "before", "during", "etc.", "e.g", "i.e", "ie", "eg"
    ]

    // MARK: - Resume text

    static func resumeText(_ doc: ResumeDocument) -> String {
        var parts: [String] = [doc.name, doc.headline]
        for block in doc.blocks {
            parts.append(block.title)
            for node in block.nodes {
                switch node {
                case .section(let s): parts.append(s)
                case .entry(let title, let subtitle, _, _): parts.append(title); if let subtitle { parts.append(subtitle) }
                case .paragraph(let s): parts.append(s)
                case .bullet(let s): parts.append(s)
                }
            }
        }
        return parts.joined(separator: "\n")
    }

    // MARK: - Structure checks

    static func structureChecks(_ doc: ResumeDocument) -> [ATSReport.Check] {
        var checks: [ATSReport.Check] = []
        func add(_ status: ATSReport.Check.Status, _ title: String, _ detail: String) {
            checks.append(.init(status: status, title: title, detail: detail))
        }

        // Contact details
        if doc.email != nil {
            add(.pass, "Email", "A valid email address is listed.")
        } else {
            add(.fail, "Email", "Add a valid email address so recruiters can reach you.")
        }
        if doc.contactParts.contains(where: { ContactValidation.isValidPhone($0) }) {
            add(.pass, "Phone", "A phone number is listed.")
        } else {
            add(.warn, "Phone", "Consider adding a phone number.")
        }

        // Sections
        let kinds = Set(doc.blocks.map(\.kind))
        add(kinds.contains(.experience) ? .pass : .fail, "Experience section",
            kinds.contains(.experience) ? "Found." : "Most systems expect a work experience section.")
        add(kinds.contains(.education) ? .pass : .warn, "Education section",
            kinds.contains(.education) ? "Found." : "Add education, even if brief.")
        add(kinds.contains(.skills) ? .pass : .warn, "Skills section",
            kinds.contains(.skills) ? "Found." : "A skills section helps keyword matching.")

        // Bullets
        let bullets = doc.blocks.flatMap(\.nodes).compactMap { node -> String? in
            if case .bullet(let s) = node { return s } else { return nil }
        }
        if bullets.isEmpty {
            add(.warn, "Achievements", "Use bullet points to describe what you did.")
        } else {
            let withNumbers = bullets.filter { $0.contains(where: \.isNumber) }.count
            let share = Double(withNumbers) / Double(bullets.count)
            add(share >= 0.25 ? .pass : .warn, "Measurable results",
                share >= 0.25 ? "\(withNumbers) of \(bullets.count) bullets include numbers."
                              : "Only \(withNumbers) of \(bullets.count) bullets include numbers. Add metrics where you can.")
            let long = bullets.filter { $0.count > 220 }.count
            if long > 0 { add(.warn, "Bullet length", "\(long) bullet(s) run over 220 characters. Shorter reads better.") }
        }

        // Length
        let words = tokens(in: resumeText(doc)).count
        if words < 150 {
            add(.warn, "Length", "About \(words) words. Most resumes land between 300 and 700.")
        } else if words > 900 {
            add(.warn, "Length", "About \(words) words. Consider trimming to one or two pages.")
        } else {
            add(.pass, "Length", "About \(words) words.")
        }

        return checks
    }
}
