import Foundation

struct ParsedItem {
    var headline = ""
    var subheadline: String?
    var start: Date?
    var end: Date?
    var bullets: [String] = []

    var isEmpty: Bool { headline.isEmpty && subheadline == nil && start == nil && bullets.isEmpty }
}

struct ParsedSection {
    var kind: SectionKind
    var title: String
    var items: [ParsedItem]
}

struct ParsedResume {
    var name = ""
    var headline = ""
    var email = ""
    var phone = ""
    var location = ""
    var links: [LinkItem] = []
    var sections: [ParsedSection] = []

    var isEmpty: Bool { name.isEmpty && sections.isEmpty }
}

/// Turns recognized text lines into a structured resume. It uses plain rules (section
/// headings, date ranges, bullets, contact patterns), so it runs on any device, and
/// the result is always editable afterwards.
enum ResumeTextParser {

    // MARK: Entry point

    static func parse(lines rawLines: [String]) -> ParsedResume {
        let lines = rawLines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !isPageNumber($0) }

        var result = ParsedResume()
        guard !lines.isEmpty else { return result }

        // Split into header and sections.
        var headingPositions: [(index: Int, kind: SectionKind, title: String)] = []
        for (i, line) in lines.enumerated() {
            if let h = heading(for: line) { headingPositions.append((i, h.kind, h.title)) }
        }

        let headerEnd = headingPositions.first?.index ?? min(lines.count, 8)
        parseHeader(Array(lines[0..<headerEnd]), into: &result)

        for (n, position) in headingPositions.enumerated() {
            let end = n + 1 < headingPositions.count ? headingPositions[n + 1].index : lines.count
            let body = Array(lines[(position.index + 1)..<max(position.index + 1, end)])
            guard !body.isEmpty else { continue }
            let items = parseBody(body, kind: position.kind)
            if !items.isEmpty {
                result.sections.append(ParsedSection(kind: position.kind, title: position.title, items: items))
            }
        }

        // No headings at all: keep the text as a summary so nothing is lost.
        if result.sections.isEmpty, lines.count > headerEnd {
            let rest = lines[headerEnd...].joined(separator: " ")
            result.sections.append(ParsedSection(kind: .summary, title: "Summary", items: [ParsedItem(headline: rest)]))
        }
        return result
    }

    // MARK: Headings

    private static let headingMap: [String: (SectionKind, String)] = [
        "summary": (.summary, "Summary"), "professional summary": (.summary, "Summary"),
        "profile": (.summary, "Summary"), "objective": (.summary, "Summary"),
        "career objective": (.summary, "Summary"), "about me": (.summary, "Summary"), "about": (.summary, "Summary"),
        "experience": (.experience, "Experience"), "work experience": (.experience, "Experience"),
        "professional experience": (.experience, "Experience"), "employment": (.experience, "Experience"),
        "employment history": (.experience, "Experience"), "work history": (.experience, "Experience"),
        "career history": (.experience, "Experience"),
        "education": (.education, "Education"), "academic background": (.education, "Education"),
        "academics": (.education, "Education"), "qualifications": (.education, "Education"),
        "skills": (.skills, "Skills"), "technical skills": (.skills, "Skills"), "key skills": (.skills, "Skills"),
        "core competencies": (.skills, "Skills"), "skills and tools": (.skills, "Skills"), "tech stack": (.skills, "Skills"),
        "projects": (.projects, "Projects"), "personal projects": (.projects, "Projects"),
        "key projects": (.projects, "Projects"), "academic projects": (.projects, "Projects"),
        "achievements": (.achievements, "Achievements"), "accomplishments": (.achievements, "Achievements"),
        "awards": (.achievements, "Awards"), "honors": (.achievements, "Honors"),
        "certifications": (.achievements, "Certifications"), "certificates": (.achievements, "Certifications"),
        "languages": (.custom, "Languages"), "interests": (.custom, "Interests"), "hobbies": (.custom, "Interests"),
        "volunteering": (.custom, "Volunteering"), "volunteer experience": (.custom, "Volunteering"),
        "publications": (.custom, "Publications"), "references": (.custom, "References"),
        "training": (.custom, "Training"), "courses": (.custom, "Courses"), "activities": (.custom, "Activities")
    ]

    static func heading(for line: String) -> (kind: SectionKind, title: String)? {
        let words = line.split(separator: " ")
        guard words.count <= 4, line.count <= 36 else { return nil }
        let key = line.lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: ":-–—•|· \t"))
            .replacingOccurrences(of: "&", with: "and")
        guard let match = headingMap[key] else { return nil }
        return (match.0, match.1)
    }

    private static func isPageNumber(_ line: String) -> Bool {
        let t = line.lowercased()
        if t.allSatisfy({ $0.isNumber }) && t.count <= 2 { return true }
        return t.range(of: #"^page\s+\d+(\s+of\s+\d+)?$"#, options: .regularExpression) != nil
    }

    // MARK: Header

    private static func parseHeader(_ lines: [String], into result: inout ParsedResume) {
        var leftovers: [String] = []
        for original in lines {
            var line = original

            // Email
            if let range = line.range(of: #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}"#, options: .regularExpression) {
                if result.email.isEmpty { result.email = String(line[range]) }
                line.removeSubrange(range)
            }

            // Links
            let urlPattern = #"(?:https?://)?(?:www\.)?[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.(?:com|io|dev|me|net|org|co|app|in)(?:/[^\s,|]*)?"#
            while let range = line.range(of: urlPattern, options: .regularExpression) {
                let found = String(line[range])
                if let url = ContactValidation.normalizedURL(found) {
                    let host = url.host?.replacingOccurrences(of: "www.", with: "") ?? found
                    let label = host.contains("linkedin") ? "LinkedIn" : host.contains("github") ? "GitHub" : host
                    if !result.links.contains(where: { $0.url == url.absoluteString }) {
                        result.links.append(LinkItem(label: label, url: url.absoluteString))
                    }
                }
                line.removeSubrange(range)
            }

            // Phone
            if let range = line.range(of: #"\+?\d[\d\s().\-]{7,}\d"#, options: .regularExpression) {
                let candidate = String(line[range])
                let isYearRange = candidate.range(of: #"^(19|20)\d{2}\s*[-–]\s*(19|20)\d{2}$"#, options: .regularExpression) != nil
                if !isYearRange, ContactValidation.isValidPhone(candidate) {
                    if result.phone.isEmpty { result.phone = ContactValidation.sanitizePhone(candidate).trimmingCharacters(in: .whitespaces) }
                    line.removeSubrange(range)
                }
            }

            let cleaned = line
                .replacingOccurrences(of: #"[|•·▪●]"#, with: " ", options: .regularExpression)
                .replacingOccurrences(of: #"(?i)\b(email|e-mail|phone|mobile|tel|linkedin|github|portfolio|website)\s*:?"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-–—\t"))
            if cleaned.count > 1 { leftovers.append(cleaned.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)) }
        }

        // First leftover is the name; a short place-like line is the location; the next is the headline.
        for text in leftovers {
            if result.name.isEmpty {
                result.name = text
            } else if result.location.isEmpty, looksLikeLocation(text) {
                result.location = text
            } else if result.headline.isEmpty, text.count <= 70 {
                result.headline = text
            }
        }
    }

    private static func looksLikeLocation(_ text: String) -> Bool {
        text.contains(",") && text.count <= 40 && !text.contains(where: \.isNumber) && text.split(separator: " ").count <= 5
    }

    // MARK: Bodies

    private static func parseBody(_ lines: [String], kind: SectionKind) -> [ParsedItem] {
        switch kind {
        case .summary:
            let text = lines.map { stripBullet($0).text }.joined(separator: " ")
            return text.isEmpty ? [] : [ParsedItem(headline: text)]
        case .skills:
            return parseSkills(lines)
        default:
            return parseEntries(lines, kind: kind)
        }
    }

    private static func parseSkills(_ lines: [String]) -> [ParsedItem] {
        var items: [ParsedItem] = []
        var loose = ParsedItem()
        for line in lines {
            let text = stripBullet(line).text
            if let colon = text.firstIndex(of: ":"),
               text.distance(from: text.startIndex, to: colon) <= 32,
               !text.lowercased().hasPrefix("http") {
                let category = String(text[..<colon]).trimmingCharacters(in: .whitespaces)
                let rest = String(text[text.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                items.append(ParsedItem(headline: category, bullets: rest.isEmpty ? [] : [rest]))
            } else if let last = items.indices.last, let previous = items[last].bullets.last,
                      isContinuation(previous: previous, line: text) {
                // A category line that wrapped onto the next line.
                items[last].bullets[items[last].bullets.count - 1] = previous + " " + text
            } else {
                loose.bullets.append(text)
            }
        }
        if !loose.bullets.isEmpty { items.insert(loose, at: 0) }
        return items
    }

    private static func parseEntries(_ lines: [String], kind: SectionKind) -> [ParsedItem] {
        var items: [ParsedItem] = []
        var current: ParsedItem?
        var lastWasBullet = false

        func flush() {
            if let c = current, !c.isEmpty { items.append(c) }
            current = nil
        }

        for line in lines {
            let (isBullet, text) = stripBullet(line)

            if isBullet {
                if current == nil { current = ParsedItem() }
                current?.bullets.append(text)
                lastWasBullet = true
                continue
            }

            // A wrapped bullet line continues the previous bullet.
            if lastWasBullet, let last = current?.bullets.last, isContinuation(previous: last, line: text),
               extractDateRange(from: text).range == nil {
                if var c = current, !c.bullets.isEmpty {
                    c.bullets[c.bullets.count - 1] = last + " " + text
                    current = c
                }
                continue
            }
            lastWasBullet = false

            let (clean, range) = extractDateRange(from: text)

            if kind == .achievements {
                flush()
                current = ParsedItem(headline: clean.isEmpty ? text : clean)
                continue
            }

            if let range {
                // A date alone on its own line belongs to the entry above it.
                if clean.isEmpty, var c = current, c.start == nil, c.bullets.isEmpty {
                    c.start = range.start
                    c.end = range.end
                    current = c
                } else {
                    flush()
                    current = ParsedItem(headline: clean, start: range.start, end: range.end)
                }
                continue
            }

            if var c = current, c.bullets.isEmpty {
                if c.headline.isEmpty {
                    c.headline = text
                } else if c.subheadline == nil {
                    c.subheadline = text
                } else {
                    flush()
                    current = ParsedItem(headline: text)
                    continue
                }
                current = c
            } else {
                flush()
                current = ParsedItem(headline: text)
            }
        }
        flush()
        return items
    }

    // MARK: Helpers

    static func stripBullet(_ line: String) -> (isBullet: Bool, text: String) {
        let pattern = #"^\s*(?:[•●▪■◦·»›*]|[-–—])\s*"#
        if let range = line.range(of: pattern, options: .regularExpression) {
            return (true, String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces))
        }
        return (false, line)
    }

    /// True when `line` looks like the rest of a sentence that wrapped onto a new line.
    private static func isContinuation(previous: String, line: String) -> Bool {
        guard let first = line.first else { return false }
        if first.isLowercase || first.isNumber { return true }
        if let last = previous.last, ",;(&/".contains(last) { return true }
        // The previous line stopped on a connecting word, so the sentence isn't finished.
        let connectors: Set<String> = ["a", "an", "and", "as", "at", "by", "for", "from", "in", "of", "on", "or", "the", "to", "with"]
        if let lastWord = previous.lowercased().split(separator: " ").last, connectors.contains(String(lastWord)) { return true }
        return false
    }

    private static let monthNames = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

    private static let datePoint = #"(?:(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\.?,?\s+)?(?:19|20)\d{2}"#
    private static let rangePattern = "(\(datePoint))\\s*(?:-|–|—|to)\\s*(\(datePoint)|Present|Current|Now|Today|Ongoing)"

    /// Removes a "Jan 2020 – Present" style range from the line.
    /// `end` is nil for "Present". Returns the line without the range.
    static func extractDateRange(from line: String) -> (clean: String, range: (start: Date, end: Date?)?) {
        guard let regex = try? NSRegularExpression(pattern: rangePattern, options: [.caseInsensitive]) else { return (line, nil) }
        let ns = line as NSString
        guard let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges >= 3 else { return (line, nil) }

        let startText = ns.substring(with: match.range(at: 1))
        let endText = ns.substring(with: match.range(at: 2))
        guard let start = parsePoint(startText) else { return (line, nil) }
        let isPresent = ["present", "current", "now", "today", "ongoing"].contains(endText.lowercased())
        let end = isPresent ? nil : parsePoint(endText)
        if !isPresent && end == nil { return (line, nil) }

        var clean = ns.replacingCharacters(in: match.range, with: "")
        clean = clean.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:|-–—()\t"))
        return (clean, (start, end))
    }

    private static func parsePoint(_ text: String) -> Date? {
        guard let yearRange = text.range(of: #"(?:19|20)\d{2}"#, options: .regularExpression),
              let year = Int(text[yearRange]) else { return nil }
        let lower = text.lowercased()
        let month = (monthNames.firstIndex { lower.contains($0) } ?? 0) + 1
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: 1))
    }
}

// MARK: - Build the app's model

extension ParsedResume {
    /// Creates an un-inserted `Resume`. The caller inserts it into the model context.
    func makeResume(layout: ScanLayout) -> Resume {
        let person = Person(fullName: name, headline: headline, email: email, phone: phone, location: location, links: links)

        var sectionModels: [SectionModel] = []
        for parsed in sections {
            let items = parsed.items.map { p -> ItemModel in
                ItemModel(headline: p.headline,
                          subheadline: p.subheadline,
                          startDate: p.start,
                          endDate: p.end,
                          bullets: p.bullets)
            }
            sectionModels.append(SectionModel(kind: parsed.kind, title: parsed.title, items: items))
        }

        let theme = ThemeModel.default
        theme.template = layout.template
        if let hex = layout.accentHex { theme.accentHex = hex }

        let resume = Resume(title: name.isEmpty ? "Scanned resume" : "\(name) (scanned)",
                            person: person, sections: sectionModels, theme: theme)
        resume.renumber()
        return resume
    }
}
