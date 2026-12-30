import Foundation
import SwiftData
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The edits the assistant is allowed to make. Every change is validated, applied to the
/// resume, and recorded with an undo closure, so the user can always take it back.
@MainActor
final class AssistantActions {
    struct Change: Identifiable {
        let id = UUID()
        let summary: String
        let undo: () -> Void
    }

    let resume: Resume
    let context: ModelContext
    private(set) var changes: [Change] = []
    /// Called after every change so the UI can refresh.
    var onChange: () -> Void = {}

    init(resume: Resume, context: ModelContext) {
        self.resume = resume
        self.context = context
    }

    // MARK: Undo

    func undoLast() {
        guard let last = changes.popLast() else { return }
        last.undo()
        save()
    }

    func undoAll() {
        while let last = changes.popLast() { last.undo() }
        save()
    }

    private func record(_ summary: String, undo: @escaping () -> Void) {
        changes.append(Change(summary: summary, undo: undo))
        save()
    }

    private func save() {
        resume.touch()
        try? context.save()
        onChange()
    }

    // MARK: State summary for the prompt

    var stateDescription: String {
        let t = resume.theme
        let sections = resume.orderedSections.map { "\($0.title)\($0.isVisible ? "" : " (hidden)")" }.joined(separator: ", ")
        return "Current: template \(t.template.displayName) (\(t.template.supportsColor ? "supports color" : "black and white only")), accent \(t.accentHex), text size \(Int(t.bodySize)), margins \(Int(t.marginPt)), paper \(t.pageFormatRaw == "a4" ? "A4" : "US Letter"). Sections: \(sections)."
    }

    // MARK: Actions

    func setAccent(_ input: String) -> String {
        let theme = resume.theme
        guard theme.template.supportsColor else {
            return "The \(theme.template.displayName) template is black and white. Switch to a color template first."
        }
        guard let hex = Self.hex(from: input) else {
            return "I couldn't understand that color. Use a name like blue or teal, or a hex code like #1565C0."
        }
        let old = theme.accentHex
        theme.accentHex = hex
        record("Accent color \(old) → \(hex)") { theme.accentHex = old }
        return "Accent color is now \(hex)."
    }

    func setTemplate(_ input: String) -> String {
        let key = input.lowercased().trimmingCharacters(in: .whitespaces)
        guard let template = ResumeTemplate.allCases.first(where: {
            $0.rawValue == key || $0.displayName.lowercased() == key
        }) else {
            let names = ResumeTemplate.allCases.map(\.displayName).joined(separator: ", ")
            return "Unknown template. Available: \(names)."
        }
        let theme = resume.theme
        let old = theme.template
        theme.template = template
        record("Template \(old.displayName) → \(template.displayName)") { theme.template = old }
        return "Switched to the \(template.displayName) template."
    }

    func setTextSize(_ points: Int) -> String {
        let theme = resume.theme
        let value = Double(min(max(points, 9), 13))
        let old = theme.bodySize
        theme.bodySize = value
        record("Text size \(Int(old)) → \(Int(value))") { theme.bodySize = old }
        return "Text size is now \(Int(value)) pt."
    }

    func setMargins(_ points: Int) -> String {
        let theme = resume.theme
        let value = Double(min(max(points, 24), 72))
        let old = theme.marginPt
        theme.marginPt = value
        record("Margins \(Int(old)) → \(Int(value))") { theme.marginPt = old }
        return "Margins are now \(Int(value)) pt."
    }

    func setPaper(_ input: String) -> String {
        let theme = resume.theme
        let raw: String
        switch input.lowercased().replacingOccurrences(of: " ", with: "") {
        case "a4": raw = PDFPageFormat.a4.rawValue
        case "letter", "usletter", "us": raw = PDFPageFormat.usLetter.rawValue
        default: return "Paper size must be A4 or US Letter."
        }
        let old = theme.pageFormatRaw
        theme.pageFormatRaw = raw
        record("Paper size") { theme.pageFormatRaw = old }
        return "Paper size set."
    }

    func setGradient(_ on: Bool) -> String {
        let theme = resume.theme
        guard theme.template.usesFill else { return "The \(theme.template.displayName) template has no gradient area." }
        let old = theme.useGradient
        theme.useGradient = on
        record("Gradient \(on ? "on" : "off")") { theme.useGradient = old }
        return "Gradient is \(on ? "on" : "off")."
    }

    func setProfileField(_ field: String, value: String) -> String {
        let old = resume.person
        var person = old
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        switch field.lowercased() {
        case "name", "fullname", "full name": person.fullName = v
        case "headline", "title", "job title": person.headline = v
        case "location", "city": person.location = v
        case "email":
            let clean = ContactValidation.sanitizeEmail(v)
            guard clean.isEmpty || ContactValidation.isValidEmail(clean) else { return "That email address doesn't look valid." }
            person.email = clean
        case "phone":
            let clean = ContactValidation.sanitizePhone(v)
            guard clean.isEmpty || ContactValidation.isValidPhone(clean) else { return "That phone number doesn't look valid." }
            person.phone = clean
        default:
            return "I can change name, headline, email, phone or location."
        }
        resume.person = person
        record("Profile \(field)") { [resume] in resume.person = old }
        return "Updated \(field)."
    }

    func setSummary(_ text: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "The summary can't be empty." }
        if let section = resume.orderedSections.first(where: { $0.kind == .summary }) {
            let item: ItemModel
            if let existing = section.orderedItems.first {
                item = existing
            } else {
                item = ItemModel(headline: "")
                context.insert(item)
                section.items.append(item)
            }
            let oldHeadline = item.headline
            let oldBullets = item.bullets
            item.headline = t
            item.bullets = []
            record("Summary rewritten") { item.headline = oldHeadline; item.bullets = oldBullets }
            return "Updated the summary."
        }
        let item = ItemModel(headline: t)
        context.insert(item)
        let section = SectionModel(kind: .summary, title: SectionKind.summary.defaultTitle, items: [item])
        context.insert(section)
        resume.appendSection(section)
        record("Summary added") { [resume, context] in
            resume.sections.removeAll { $0.id == section.id }
            context.delete(item)
            context.delete(section)
            resume.renumber()
        }
        return "Added a summary."
    }

    func setSectionVisible(_ title: String, visible: Bool) -> String {
        let key = title.lowercased().trimmingCharacters(in: .whitespaces)
        guard let section = resume.orderedSections.first(where: {
            $0.title.lowercased() == key || $0.kind.rawValue == key || $0.kind.defaultTitle.lowercased() == key
        }) else {
            return "I couldn't find a section called \(title)."
        }
        let old = section.isVisible
        section.isVisible = visible
        record("\(section.title) \(visible ? "shown" : "hidden")") { section.isVisible = old }
        return "\(section.title) is now \(visible ? "shown" : "hidden")."
    }

    // MARK: Color helpers

    private static let colorNames: [String: String] = [
        "red": "#C62828", "orange": "#EF6C00", "amber": "#FFA000", "yellow": "#F9A825",
        "green": "#2E7D32", "teal": "#00897B", "cyan": "#00838F", "blue": "#1565C0",
        "navy": "#0D2B5A", "indigo": "#4F46E5", "purple": "#7B1FA2", "violet": "#6A1B9A",
        "pink": "#D81B60", "magenta": "#AD1457", "brown": "#6D4C41", "gray": "#546E7A",
        "grey": "#546E7A", "black": "#111111", "burgundy": "#7B1E3A", "olive": "#6B7A2A"
    ]

    static func hex(from input: String) -> String? {
        let t = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let named = colorNames[t] { return named }
        // "dark blue", "light green": use the base color word.
        for word in t.split(separator: " ") {
            if let named = colorNames[String(word)] { return named }
        }
        let digits = t.hasPrefix("#") ? String(t.dropFirst()) : t
        if digits.count == 6, digits.allSatisfy(\.isHexDigit) { return "#" + digits.uppercased() }
        return nil
    }
}

// MARK: - Tools the model can call

#if canImport(FoundationModels)

@available(iOS 26.0, *)
struct SetAccentColorTool: Tool {
    let name = "setAccentColor"
    let description = "Change the resume's accent color. Accepts a color name such as blue, teal or burgundy, or a hex code."
    let actions: AssistantActions

    @Generable
    struct Arguments {
        @Guide(description: "A color name or a hex code like #1565C0")
        var color: String
    }

    func call(arguments: Arguments) async throws -> String {
        await actions.setAccent(arguments.color)
    }
}

@available(iOS 26.0, *)
struct SetTemplateTool: Tool {
    let name = "setTemplate"
    let description = "Switch the resume template. Names: Modern, Accent, Banner, Sidebar, Ribbon, Profile, Classic, Compact, Plain, Elegant. Sidebar, Ribbon and Profile are two-column with a photo spot."
    let actions: AssistantActions

    @Generable
    struct Arguments {
        @Guide(description: "The template name")
        var template: String
    }

    func call(arguments: Arguments) async throws -> String {
        await actions.setTemplate(arguments.template)
    }
}

@available(iOS 26.0, *)
struct SetLayoutTool: Tool {
    let name = "setLayout"
    let description = "Change text size in points (9 to 13), margins in points (24 to 72), or paper size (A4 or US Letter). Pass only the options that should change."
    let actions: AssistantActions

    @Generable
    struct Arguments {
        @Guide(description: "Body text size in points, 9 to 13. Use 0 to leave unchanged.")
        var textSize: Int
        @Guide(description: "Page margins in points, 24 to 72. Use 0 to leave unchanged.")
        var margins: Int
        @Guide(description: "A4 or US Letter. Use an empty string to leave unchanged.")
        var paper: String
    }

    func call(arguments: Arguments) async throws -> String {
        var results: [String] = []
        if arguments.textSize > 0 { results.append(await actions.setTextSize(arguments.textSize)) }
        if arguments.margins > 0 { results.append(await actions.setMargins(arguments.margins)) }
        if !arguments.paper.isEmpty { results.append(await actions.setPaper(arguments.paper)) }
        return results.isEmpty ? "Nothing to change." : results.joined(separator: " ")
    }
}

@available(iOS 26.0, *)
struct SetGradientTool: Tool {
    let name = "setGradient"
    let description = "Turn the gradient behind the header or sidebar on or off (color templates with a filled area only)."
    let actions: AssistantActions

    @Generable
    struct Arguments {
        @Guide(description: "true for gradient, false for a solid color")
        var on: Bool
    }

    func call(arguments: Arguments) async throws -> String {
        await actions.setGradient(arguments.on)
    }
}

@available(iOS 26.0, *)
struct SetProfileFieldTool: Tool {
    let name = "setProfileField"
    let description = "Edit a profile field: name, headline, email, phone or location."
    let actions: AssistantActions

    @Generable
    struct Arguments {
        @Guide(description: "One of: name, headline, email, phone, location")
        var field: String
        @Guide(description: "The new value")
        var value: String
    }

    func call(arguments: Arguments) async throws -> String {
        await actions.setProfileField(arguments.field, value: arguments.value)
    }
}

@available(iOS 26.0, *)
struct SetSummaryTool: Tool {
    let name = "setSummary"
    let description = "Replace the resume summary text. Only use facts already in the resume or from the user."
    let actions: AssistantActions

    @Generable
    struct Arguments {
        @Guide(description: "The full new summary, two to three sentences")
        var text: String
    }

    func call(arguments: Arguments) async throws -> String {
        await actions.setSummary(arguments.text)
    }
}

@available(iOS 26.0, *)
struct SetSectionVisibilityTool: Tool {
    let name = "setSectionVisibility"
    let description = "Show or hide a whole section of the resume, such as Projects or Skills."
    let actions: AssistantActions

    @Generable
    struct Arguments {
        @Guide(description: "The section title, such as Experience")
        var section: String
        @Guide(description: "true to show, false to hide")
        var visible: Bool
    }

    func call(arguments: Arguments) async throws -> String {
        await actions.setSectionVisible(arguments.section, visible: arguments.visible)
    }
}

#endif
