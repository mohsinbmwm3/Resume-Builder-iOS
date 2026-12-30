import Foundation

/// A platform-independent description of a resume, used for backup, restore and, later, sync with
/// other platforms. It only holds plain values, so Android, a backend or a website can read it.
///
/// Compatibility rules:
/// - Add new optional fields freely; readers must ignore keys they don't know.
/// - Bump `currentVersion` only for changes that older readers can't understand.
struct ResumeFile: Codable {
    static let currentVersion = 1

    var schemaVersion: Int = ResumeFile.currentVersion
    // Optional so files written by other platforms don't have to include them.
    var exportedAt: Date? = Date()
    var app: String? = "ResumeBuilder"
    var resumes: [ResumeDTO]
}

struct ResumeDTO: Codable {
    var id: UUID
    var title: String
    var updatedAt: Date
    var person: Person
    var sections: [SectionDTO]
    var theme: ThemeDTO
    var layoutMode: String
    var blocks: [Block]
    /// Profile photo as JPEG, base64 in JSON.
    var photo: Data?
}

struct SectionDTO: Codable {
    var kind: String
    var title: String
    var isVisible: Bool
    var items: [ItemDTO]
}

struct ItemDTO: Codable {
    var headline: String
    var subheadline: String?
    var startDate: Date?
    var endDate: Date?
    var location: String?
    var bullets: [String]
}

struct ThemeDTO: Codable {
    var template: String
    var accentHex: String
    var bodySize: Double
    var marginPt: Double
    var spacingScale: Double
    var pageFormat: String
    var useGradient: Bool
}

enum ResumeSchemaError: LocalizedError {
    case notAResumeFile
    case newerVersion(Int)
    case empty

    var errorDescription: String? {
        switch self {
        case .notAResumeFile: return "That file isn't a resume backup from this app."
        case .newerVersion(let v): return "That backup was made by a newer version of the app (format \(v)). Update the app to open it."
        case .empty: return "The backup has no resumes in it."
        }
    }
}

enum ResumeSchema {

    // MARK: Export

    static func dto(from resume: Resume) -> ResumeDTO {
        let theme = resume.theme
        return ResumeDTO(
            id: resume.id,
            title: resume.title,
            updatedAt: resume.updatedAt,
            person: resume.person,
            sections: resume.orderedSections.map { section in
                SectionDTO(kind: section.kind.rawValue,
                           title: section.title,
                           isVisible: section.isVisible,
                           items: section.orderedItems.map { item in
                    ItemDTO(headline: item.headline,
                            subheadline: item.subheadline,
                            startDate: item.startDate,
                            endDate: item.endDate,
                            location: item.resolvedLocation,
                            bullets: item.bullets)
                })
            },
            theme: ThemeDTO(template: theme.templateRaw,
                            accentHex: theme.accentHex,
                            bodySize: theme.bodySize,
                            marginPt: theme.marginPt,
                            spacingScale: theme.spacingScale,
                            pageFormat: theme.pageFormatRaw,
                            useGradient: theme.useGradient),
            layoutMode: resume.layoutMode.rawValue,
            blocks: resume.blocks,
            photo: resume.photoData
        )
    }

    static func encode(_ resumes: [Resume]) throws -> Data {
        let file = ResumeFile(resumes: resumes.map(dto(from:)))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(file)
    }

    // MARK: Import

    /// Reads a backup and builds new, un-inserted resumes with fresh ids, so importing never
    /// collides with or overwrites what is already in the library.
    static func decode(_ data: Data) throws -> [Resume] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let file: ResumeFile
        do {
            file = try decoder.decode(ResumeFile.self, from: data)
        } catch {
            throw ResumeSchemaError.notAResumeFile
        }
        guard file.schemaVersion <= ResumeFile.currentVersion else {
            throw ResumeSchemaError.newerVersion(file.schemaVersion)
        }
        guard !file.resumes.isEmpty else { throw ResumeSchemaError.empty }
        return file.resumes.map(makeResume(from:))
    }

    static func makeResume(from dto: ResumeDTO) -> Resume {
        let theme = ThemeModel.default
        theme.templateRaw = ResumeTemplate(rawValue: dto.theme.template)?.rawValue ?? ResumeTemplate.classic.rawValue
        theme.accentHex = dto.theme.accentHex
        theme.bodySize = min(max(dto.theme.bodySize, 9), 13)
        theme.marginPt = min(max(dto.theme.marginPt, 24), 72)
        theme.spacingScale = min(max(dto.theme.spacingScale, 0.6), 1.6)
        theme.pageFormatRaw = PDFPageFormat(rawValue: dto.theme.pageFormat)?.rawValue ?? PDFPageFormat.usLetter.rawValue
        theme.useGradient = dto.theme.useGradient

        let sections: [SectionModel] = dto.sections.map { s in
            let items = s.items.map { i in
                ItemModel(headline: i.headline, subheadline: i.subheadline,
                          startDate: i.startDate, endDate: i.endDate,
                          bullets: i.bullets, location: i.location)
            }
            return SectionModel(kind: SectionKind(rawValue: s.kind) ?? .custom,
                                title: s.title, items: items, isVisible: s.isVisible)
        }

        let resume = Resume(title: dto.title,
                            person: dto.person,
                            sections: sections,
                            theme: theme,
                            layoutMode: LayoutMode(rawValue: dto.layoutMode) ?? .structured,
                            blocks: dto.blocks)
        resume.photoData = dto.photo
        resume.renumber()
        return resume
    }
}
