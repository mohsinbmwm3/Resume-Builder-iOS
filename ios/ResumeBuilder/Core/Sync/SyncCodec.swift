import Foundation

enum SyncCollection: String, CaseIterable {
    case resume, coverLetter, application, careerProfile, careerItem, achievement, careerSkill
}

// Plain values for each kind of document. They match the server's JSON documents and can be read by
// other platforms. Add new optional fields freely; readers ignore keys they don't know.

struct CoverLetterDTO: Codable {
    var id: UUID
    var title: String
    var companyName: String
    var role: String
    var hiringManager: String
    var jobDescription: String
    var body: String
    var toneRaw: String
    var styleRaw: String
    var accentHex: String
    var pageFormatRaw: String
    var resumeID: UUID?
    var sender: Person
    var date: Date
    var createdAt: Date
    var updatedAt: Date
}

struct ApplicationDTO: Codable {
    var id: UUID
    var company: String
    var role: String
    var statusRaw: String
    var appliedDate: Date?
    var jobURL: String
    var location: String
    var salary: String
    var notes: String
    var jobDescription: String
    var resumeID: UUID?
    var resumeTitle: String
    var rounds: [InterviewRound]
    var createdAt: Date
    var updatedAt: Date
}

struct CareerProfileDTO: Codable {
    var id: UUID
    var person: Person
    var summary: String
    var createdAt: Date
    var updatedAt: Date
}

struct CareerItemDTO: Codable {
    var id: UUID
    var kindRaw: String
    var organization: String
    var title: String
    var location: String
    var startDate: Date?
    var endDate: Date?
    var createdAt: Date
    var updatedAt: Date
}

struct AchievementDTO: Codable {
    var id: UUID
    var text: String
    var tags: [String]
    var itemID: UUID?
    var sourceRaw: String
    var isPinned: Bool
    var createdAt: Date
    var updatedAt: Date
}

struct CareerSkillDTO: Codable {
    var id: UUID
    var name: String
    var group: String
    var updatedAt: Date
}

enum SyncCodec {
    /// Documents larger than this are sent without the photo. The server limit is 300 KB.
    static let maxDocumentBytes = 280_000

    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        // Sorted keys make the same content always produce the same bytes, which the change check relies on.
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: data)
    }
}
