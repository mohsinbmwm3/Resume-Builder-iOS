import Foundation
import SwiftData

enum CoverLetterStyle: String, CaseIterable, Identifiable {
    case classic, modern, executive

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// Picks the letter style that goes with a resume template, so the two look like a set.
    static func matching(_ template: ResumeTemplate) -> CoverLetterStyle {
        if template.usesFill { return .modern }
        if template.supportsColor { return .executive }
        return .classic
    }
}

@Model
final class CoverLetter: Identifiable {
    @Attribute(.unique) var id: UUID
    var title: String
    var companyName: String
    var role: String
    var hiringManager: String
    var jobDescription: String
    /// Paragraphs separated by a blank line. The greeting and sign-off are added when rendering.
    var body: String
    var toneRaw: String
    var styleRaw: String
    var accentHex: String
    var pageFormatRaw: String
    /// The resume this letter was written from, so style and details can match.
    var resumeID: UUID?
    /// Copy of the sender's details at the time of writing.
    var sender: Person
    var date: Date
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(),
         title: String = "Cover letter",
         companyName: String = "",
         role: String = "",
         hiringManager: String = "",
         jobDescription: String = "",
         body: String = "",
         tone: CoverLetterTone = .professional,
         style: CoverLetterStyle = .classic,
         accentHex: String = "#4F46E5",
         pageFormatRaw: String = "usLetter",
         resumeID: UUID? = nil,
         sender: Person = Person()) {
        self.id = id
        self.title = title
        self.companyName = companyName
        self.role = role
        self.hiringManager = hiringManager
        self.jobDescription = jobDescription
        self.body = body
        self.toneRaw = tone.rawValue
        self.styleRaw = style.rawValue
        self.accentHex = accentHex
        self.pageFormatRaw = pageFormatRaw
        self.resumeID = resumeID
        self.sender = sender
        self.date = Date()
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var tone: CoverLetterTone {
        get { CoverLetterTone(rawValue: toneRaw) ?? .professional }
        set { toneRaw = newValue.rawValue }
    }

    var style: CoverLetterStyle {
        get { CoverLetterStyle(rawValue: styleRaw) ?? .classic }
        set { styleRaw = newValue.rawValue }
    }

    func touch() { updatedAt = Date() }

    /// "Acme · Senior iOS Engineer", or whichever parts exist.
    var displayTitle: String {
        let parts = [companyName, role].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return parts.isEmpty ? title : parts.joined(separator: " · ")
    }

    /// Fills the sender, style and color from a resume.
    func apply(resume: Resume) {
        resumeID = resume.id
        sender = resume.person
        style = CoverLetterStyle.matching(resume.theme.template)
        if resume.theme.template.supportsColor { accentHex = resume.theme.accentHex }
        pageFormatRaw = resume.theme.pageFormatRaw
    }
}

/// Text rules for letters: tidying model output and a draft that needs no AI.
enum CoverLetterText {

    /// Removes a greeting or sign-off the model added anyway, and normalizes paragraph breaks.
    static func tidy(_ raw: String) -> String {
        var lines = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }

        // Leading blank lines and a "Dear ..." line.
        while let first = lines.first, first.isEmpty { lines.removeFirst() }
        if let first = lines.first, first.lowercased().hasPrefix("dear ") { lines.removeFirst() }

        // Trailing sign-off ("Sincerely," / "Best regards," and a name).
        let signOffs = ["sincerely", "best regards", "kind regards", "regards", "best", "yours sincerely", "thank you"]
        func isSignOff(_ s: String) -> Bool {
            signOffs.contains(s.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ",. ")))
        }
        // A sign-off followed by a short name line: drop both.
        let nonEmpty = lines.enumerated().filter { !$0.element.isEmpty }
        if nonEmpty.count >= 2,
           let name = nonEmpty.last, let before = nonEmpty.dropLast().last,
           isSignOff(before.element), name.element.split(separator: " ").count <= 4 {
            lines.removeSubrange(before.offset...)
        }
        while let last = lines.last {
            let l = last.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ",. "))
            if last.isEmpty || signOffs.contains(l) { lines.removeLast() } else { break }
        }
        // A short trailing line after a removed sign-off is usually the name.
        let text = lines.joined(separator: "\n")
        let paragraphs = text.components(separatedBy: "\n\n")
            .map { $0.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return paragraphs.joined(separator: "\n\n")
    }

    /// A plain, honest draft built from the resume and job details. Used when AI isn't available.
    static func fallbackDraft(resume: ResumeSnapshot, company: String, role: String, tone: CoverLetterTone) -> String {
        let company = company.trimmingCharacters(in: .whitespacesAndNewlines)
        let role = role.trimmingCharacters(in: .whitespacesAndNewlines)
        let roleText = role.isEmpty ? "the position" : "the \(role) position"
        let companyText = company.isEmpty ? "your team" : company
        let headline = resume.headline.trimmingCharacters(in: .whitespacesAndNewlines)
        let who = headline.isEmpty ? "a motivated professional" : "a \(headline.prefix(1).lowercased() + headline.dropFirst())"

        let open: String
        let close: String
        switch tone {
        case .professional:
            open = "I am writing to apply for \(roleText) at \(companyText). As \(who), I believe my background is a strong match for what you are looking for."
            close = "I would welcome the opportunity to discuss how I can contribute to \(companyText). Thank you for your time and consideration."
        case .friendly:
            open = "I was excited to see \(roleText) at \(companyText), and I'd love to be considered. As \(who), this feels like a great fit."
            close = "I'd really enjoy the chance to chat about how I could help \(companyText). Thanks so much for taking a look at my application."
        case .confident:
            open = "I'm applying for \(roleText) at \(companyText) because I deliver results. As \(who), I can contribute from day one."
            close = "I'd like to talk about what I can do for \(companyText). I look forward to hearing from you."
        }
        let middle = "[Add two or three sentences about the experience and results from your resume that best match this role.]"
        return [open, middle, close].joined(separator: "\n\n")
    }
}
