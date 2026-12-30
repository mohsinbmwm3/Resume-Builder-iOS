import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Wrapper around Apple's on-device language model (Foundation Models, iOS 26+).
/// Everything runs on the phone: free, offline, and nothing is uploaded.
/// The rest of the app only talks to this file, so older iOS versions simply see "unavailable".
enum OnDeviceAI {

    enum Status: Equatable {
        case available
        case unavailable(String)
    }

    enum AIError: LocalizedError {
        case unavailable(String)
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .unavailable(let why): return why
            case .failed(let detail):
                return "The AI couldn't finish that. Try rephrasing or try again.\n\nDetails: \(detail)"
            }
        }
    }

    /// Whether any AI backend can answer: Apple's on-device model, or a cloud model the user set up,
    /// depending on the chosen mode.
    static var status: Status {
        let mode = AISettings.mode
        let deviceOK = deviceStatus == .available
        if mode != .cloudOnly, deviceOK { return .available }
        if mode != .onDeviceOnly, CloudAI.isConfigured { return .available }

        if mode == .cloudOnly { return .unavailable("Add a free API key in AI settings to use cloud AI.") }
        if case .unavailable(let why) = deviceStatus {
            return mode == .onDeviceOnly
                ? .unavailable(why)
                : .unavailable(why + " You can also add a free cloud key in AI settings.")
        }
        return .unavailable("AI isn't available right now.")
    }

    /// Apple's on-device model only.
    static var deviceAvailable: Bool { deviceStatus == .available }

    static var deviceStatus: Status {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .available
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible:
                    return .unavailable("This device doesn't support Apple Intelligence.")
                case .appleIntelligenceNotEnabled:
                    return .unavailable("Turn on Apple Intelligence in Settings to use this.")
                case .modelNotReady:
                    return .unavailable("The on-device model is still getting ready. Try again in a few minutes.")
                @unknown default:
                    return .unavailable("The on-device model isn't available right now.")
                }
            @unknown default:
                return .unavailable("The on-device model isn't available right now.")
            }
        }
        #endif
        return .unavailable("On-device AI needs iOS 26 or later on a device that supports Apple Intelligence.")
    }

    static var isAvailable: Bool { status == .available }

    // MARK: - Writing help

    enum WritingKind {
        case bullet, summary, headline
    }

    enum WritingAction: String, Identifiable, CaseIterable {
        case improve, shorter, impact, fixGrammar, expand, generate

        var id: String { rawValue }

        var title: String {
            switch self {
            case .improve: return "Improve wording"
            case .shorter: return "Make it shorter"
            case .impact: return "Make it more impactful"
            case .fixGrammar: return "Fix spelling and grammar"
            case .expand: return "Expand"
            case .generate: return "Write for me"
            }
        }

        var symbol: String {
            switch self {
            case .improve: return "wand.and.stars"
            case .shorter: return "arrow.down.right.and.arrow.up.left"
            case .impact: return "bolt"
            case .fixGrammar: return "checkmark.circle"
            case .expand: return "arrow.up.left.and.arrow.down.right"
            case .generate: return "sparkles"
            }
        }

        static func actions(for kind: WritingKind, hasText: Bool) -> [WritingAction] {
            switch kind {
            case .bullet: return hasText ? [.improve, .impact, .shorter, .fixGrammar] : [.generate]
            case .summary: return hasText ? [.improve, .shorter, .expand, .fixGrammar] : [.generate]
            case .headline: return hasText ? [.improve, .generate] : [.generate]
            }
        }
    }

    private static let baseRules = """
    You help people write resumes. Be concise and specific. Use plain, professional language. \
    Never invent employers, job titles, technologies, degrees, or numbers that are not in the user's text or resume. \
    If a metric would help, write a placeholder like [X%] instead of making one up. \
    Reply with only the requested text: no quotes, no labels, no explanations.
    """

    /// Rewrites or generates text. `context` is a short description of the resume or role.
    static func write(kind: WritingKind, action: WritingAction, text: String, context: String) async throws -> String {
        let task: String
        switch (kind, action) {
        case (.bullet, .generate):
            task = "Write one resume bullet point (one sentence, starts with a strong past-tense verb) for this role. Role details: \(context)"
        case (.summary, .generate):
            task = "Write a professional resume summary of 2 to 3 sentences from the resume below.\n\(context)"
        case (.headline, .generate):
            task = "Suggest a professional headline of at most 6 words for this person, based on the resume below.\n\(context)"
        case (.headline, _):
            task = "Improve this resume headline. Keep it to at most 6 words.\nHeadline: \(text)\nResume: \(context)"
        case (_, .improve):
            task = "Improve the wording of this resume \(kind == .bullet ? "bullet point" : "summary"). Keep the same meaning and similar length.\n\(text)"
        case (_, .shorter):
            task = "Make this resume text about 30% shorter without losing the key point.\n\(text)"
        case (_, .impact):
            task = "Rewrite this resume bullet to show impact: start with a strong verb and make the result clear. Use a placeholder like [X%] if a number is missing.\n\(text)"
        case (_, .fixGrammar):
            task = "Fix spelling, grammar and punctuation only. Do not change the wording otherwise.\n\(text)"
        case (_, .expand):
            task = "Expand this text slightly with relevant detail from the resume below, staying within 3 sentences.\nText: \(text)\nResume: \(context)"
        }

        let raw = try await respond(instructions: baseRules, prompt: String(task.prefix(3500)))
        return clean(raw, singleLine: kind != .summary)
    }

    // MARK: - Speech to resume text

    /// Turns a spoken description into resume-ready text. Uses the on-device model when it's
    /// available and falls back to rule-based clean-up otherwise. Always returns something usable
    /// when the transcript isn't empty.
    static func structure(speech transcript: String, target: SpeechTarget, context: String) async -> (lines: [String], usedAI: Bool) {
        let fallback = SpeechCleanup.clean(transcript, target: target)
        guard !fallback.isEmpty, isAvailable else { return (fallback, false) }

        let task: String
        switch target {
        case .bullets:
            task = """
            Turn this spoken description into 1 to 4 resume bullet points. Each bullet is one sentence and starts with a strong past-tense verb. \
            Use only facts that were said, and keep any numbers exactly as spoken. Do not use the word "I". Output one bullet per line with no bullet symbols.
            Role: \(context)
            Spoken: \(transcript)
            """
        case .summary:
            task = """
            Turn this spoken description into a professional resume summary of 2 to 3 sentences. Use only facts that were said. Do not use the word "I".
            Spoken: \(transcript)
            """
        case .title:
            task = """
            Extract the job title from this spoken text and write it as a clean resume job title of at most 6 words, in title case. Output only the title.
            Spoken: \(transcript)
            """
        }

        do {
            let raw = try await respond(instructions: baseRules, prompt: String(task.prefix(3500)))
            let lines = raw.components(separatedBy: .newlines)
                .map { clean($0, singleLine: true) }
                .filter { !$0.isEmpty }
            if lines.isEmpty { return (fallback, false) }
            switch target {
            case .bullets: return (Array(lines.prefix(4)), true)
            case .summary: return ([lines.joined(separator: " ")], true)
            case .title: return ([lines[0]], true)
            }
        } catch {
            return (fallback, false)
        }
    }

    /// Strips quotes, bullets and labels the model sometimes adds.
    static func clean(_ raw: String, singleLine: Bool) -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["•", "-", "–", "*"] where t.hasPrefix(prefix) {
            t = String(t.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”"))
        if singleLine {
            t = t.components(separatedBy: .newlines).first ?? t
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Core call

    /// Routes to the right backend. On-device first in Automatic mode; if it fails or isn't
    /// supported, uses the cloud model when the user has set one up.
    static func respond(instructions: String, prompt: String) async throws -> String {
        let mode = AISettings.mode
        let cloudOK = mode != .onDeviceOnly && CloudAI.isConfigured

        if mode != .cloudOnly, deviceAvailable {
            do {
                let answer = try await deviceRespond(instructions: instructions, prompt: prompt)
                AIUsage.recordUse(.onDevice)
                return answer
            } catch {
                guard cloudOK else { throw error }
                // Fall through to the cloud model.
            }
        }
        if cloudOK {
            let answer = try await CloudAI.respond(instructions: instructions, prompt: prompt)
            AIUsage.recordUse(.cloud)
            return answer
        }
        if case .unavailable(let why) = status { throw AIError.unavailable(why) }
        throw AIError.failed("No AI backend is available.")
    }

    private static func deviceRespond(instructions: String, prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .unavailable(let why) = deviceStatus { throw AIError.unavailable(why) }
            do {
                let session = LanguageModelSession(instructions: instructions)
                let response = try await session.respond(to: prompt)
                return response.content
            } catch {
                print("OnDeviceAI error: \(error)")
                throw AIError.failed(String(describing: error))
            }
        }
        #endif
        if case .unavailable(let why) = deviceStatus { throw AIError.unavailable(why) }
        throw AIError.failed("Foundation Models isn't available in this build.")
    }
}

// MARK: - Resume context for prompts

enum AIContext {
    /// A compact text version of the resume. The on-device model has a small context window,
    /// so this is capped.
    static func text(for resume: Resume, limit: Int = 1800) -> String {
        let doc = ResumeDocument(resume: resume)
        var lines: [String] = []
        if !doc.name.isEmpty { lines.append("Name: \(doc.name)") }
        if !doc.headline.isEmpty { lines.append("Headline: \(doc.headline)") }
        for block in doc.blocks {
            lines.append("\(block.title):")
            for node in block.nodes {
                switch node {
                case .section: break
                case .entry(let title, let subtitle, _, _):
                    lines.append("- " + [title, subtitle].compactMap { $0 }.joined(separator: ", "))
                case .paragraph(let s): lines.append(s)
                case .bullet(let s): lines.append("  * " + s)
                }
            }
        }
        return String(lines.joined(separator: "\n").prefix(limit))
    }
}
