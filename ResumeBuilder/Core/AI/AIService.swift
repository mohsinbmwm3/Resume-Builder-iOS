import Foundation

/// A plain-value copy of a resume that AI features work from. It doesn't depend on SwiftData,
/// so any implementation (on-device now, cloud later) can accept it.
struct ResumeSnapshot {
    var name: String
    var headline: String
    /// Compact text of the resume, already trimmed to fit small context windows.
    var text: String

    init(resume: Resume) {
        let doc = ResumeDocument(resume: resume)
        self.name = doc.name
        self.headline = doc.headline
        self.text = AIContext.text(for: resume)
    }
}

enum CoverLetterTone: String, CaseIterable, Identifiable, Codable {
    case professional, friendly, confident

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var guidance: String {
        switch self {
        case .professional: return "formal, polite and professional"
        case .friendly: return "warm, approachable and conversational while staying professional"
        case .confident: return "confident and direct, focused on results"
        }
    }
}

/// The app talks to AI through this protocol. Today there is one implementation that runs on the
/// device. A cloud implementation can be added later without changing any screen.
protocol AIService {
    /// True when this service can answer right now.
    var isAvailable: Bool { get }
    /// Why it can't, for showing to the user.
    var unavailableReason: String? { get }

    func improveSummary(_ text: String, resume: ResumeSnapshot) async throws -> String
    func improveExperience(_ text: String, role: String) async throws -> String
    func generateCoverLetter(resume: ResumeSnapshot, company: String, role: String,
                             hiringManager: String, jobDescription: String,
                             tone: CoverLetterTone) async throws -> String
}

/// Uses Apple's on-device model (iOS 26+, Apple Intelligence devices).
struct OnDeviceAIService: AIService {

    var isAvailable: Bool { OnDeviceAI.isAvailable }

    var unavailableReason: String? {
        if case .unavailable(let why) = OnDeviceAI.status { return why }
        return nil
    }

    func improveSummary(_ text: String, resume: ResumeSnapshot) async throws -> String {
        try await OnDeviceAI.write(kind: .summary, action: .improve, text: text, context: resume.text)
    }

    func improveExperience(_ text: String, role: String) async throws -> String {
        try await OnDeviceAI.write(kind: .bullet, action: .improve, text: text, context: role)
    }

    func generateCoverLetter(resume: ResumeSnapshot, company: String, role: String,
                             hiringManager: String, jobDescription: String,
                             tone: CoverLetterTone) async throws -> String {
        let jd = String(jobDescription.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1200))
        let prompt = """
        Write the body of a cover letter in a \(tone.guidance) tone. Use exactly 3 short paragraphs separated by a blank line: \
        why I'm interested in the role, the most relevant experience from my resume, and a brief closing that invites a conversation. \
        About 170 to 220 words in total. Do not include a greeting, a sign-off, my name, or placeholders for the address. \
        Use only facts from my resume. Never invent employers, skills or numbers.
        Company: \(company.isEmpty ? "the company" : company)
        Role: \(role.isEmpty ? "the role" : role)
        \(jd.isEmpty ? "" : "Job description: \(jd)")
        My resume:
        \(resume.text)
        """
        let raw = try await OnDeviceAI.respond(
            instructions: "You write honest, specific cover letters. Reply with only the letter body.",
            prompt: String(prompt.prefix(3800)))
        return CoverLetterText.tidy(raw)
    }
}

/// Where the app gets its AI. Swap the implementation here when a cloud service exists.
enum AIServices {
    static var current: AIService = OnDeviceAIService()
}
