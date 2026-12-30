import Foundation
import SwiftData
import SwiftUI

@Model
final class Resume: Identifiable {
    @Attribute(.unique) var id: UUID
    var title: String
    var person: Person
    var sections: [SectionModel]
    var theme: ThemeModel
    var layoutMode: LayoutMode
    var blocks: [Block] // used in Free-form mode
    var updatedAt: Date = Date()
    /// Profile photo, already cropped square and compressed (see `PhotoImport`).
    /// Only templates that have a photo spot draw it.
    @Attribute(.externalStorage) var photoData: Data? = nil

    init(
        id: UUID = UUID(),
        title: String = "My Résumé",
        person: Person = Person(),
        sections: [SectionModel] = [],
        theme: ThemeModel = ThemeModel.default,
        layoutMode: LayoutMode = .structured,
        blocks: [Block] = []
    ) {
        self.id = id
        self.title = title
        self.person = person
        self.sections = sections
        self.theme = theme
        self.layoutMode = layoutMode
        self.blocks = blocks
    }
}

enum LayoutMode: String, Codable, CaseIterable {
    case structured
    case freeform
}

// Link item with label and URL
struct LinkItem: Codable, Hashable, Identifiable {
    var id: UUID = .init()
    var label: String = ""          // e.g., "LinkedIn"
    var url: String = ""            // e.g., "https://linkedin.com/in/..."
}

struct Person: Codable, Hashable {
    // Empty by default so placeholder text can never leak into an exported PDF.
    var fullName: String = ""
    var headline: String = ""
    var email: String = ""
    var phone: String = ""
    var location: String = ""
    var links: [LinkItem] = []      // <-- now editable, label + url
}

@Model
final class SectionModel: Identifiable {
    @Attribute(.unique) var id: UUID
    var kind: SectionKind
    var title: String
    var items: [ItemModel]
    var isVisible: Bool
    /// SwiftData does not keep to-many relationships in order, so order is stored explicitly.
    var sortIndex: Int = 0

    init(id: UUID = UUID(), kind: SectionKind, title: String, items: [ItemModel] = [], isVisible: Bool = true) {
        self.id = id
        self.kind = kind
        self.title = title
        self.items = items
        self.isVisible = isVisible
    }
}

enum SectionKind: String, Codable, CaseIterable, Identifiable {
    case summary, experience, education, skills, projects, achievements, custom
    var id: String { rawValue }
}

@Model
final class ItemModel: Identifiable {
    @Attribute(.unique) var id: UUID
    var headline: String
    var subheadline: String?
    var startDate: Date?
    var endDate: Date?
    var bullets: [String]
    var meta: [String: String]
    /// Typed location (new). Older resumes stored this in `meta["location"]`; see `resolvedLocation`.
    var location: String? = nil
    /// Explicit order within the section. See `SectionModel.orderedItems`.
    var sortIndex: Int = 0

    init(id: UUID = UUID(), headline: String, subheadline: String? = nil, startDate: Date? = nil, endDate: Date? = nil, bullets: [String] = [], meta: [String: String] = [:], location: String? = nil) {
        self.id = id
        self.headline = headline
        self.subheadline = subheadline
        self.startDate = startDate
        self.endDate = endDate
        self.bullets = bullets
        self.meta = meta
        self.location = location
    }

    /// Location from the typed field, falling back to the legacy `meta` entry. Nil when blank.
    var resolvedLocation: String? {
        let raw = (location ?? meta["location"])?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (raw?.isEmpty ?? true) ? nil : raw
    }

    func duplicated() -> ItemModel {
        let copy = ItemModel(headline: headline, subheadline: subheadline, startDate: startDate, endDate: endDate,
                             bullets: bullets, meta: meta, location: location)
        copy.sortIndex = sortIndex
        return copy
    }
}

extension SectionModel {
    func duplicated() -> SectionModel {
        let copy = SectionModel(kind: kind, title: title, items: orderedItems.map { $0.duplicated() }, isVisible: isVisible)
        copy.sortIndex = sortIndex
        return copy
    }
}

@Model
final class ThemeModel {
    @Attribute(.unique) var id: UUID
    var name: String
    var accentHex: String
    var bodyFontName: String
    var headerFontName: String
    var bodySize: Double
    var headerSize: Double
    // Added with the formatter. Defaults let SwiftData migrate existing stores automatically.
    var templateRaw: String = "classic"
    var pageFormatRaw: String = "usLetter"
    var marginPt: Double = 48
    var spacingScale: Double = 1.0
    /// Color templates fade the accent into a darker shade behind headers and sidebars.
    var useGradient: Bool = true

    static var `default`: ThemeModel { ThemeModel(name: "Classic", accentHex: "#4F46E5", bodyFontName: "SFProText-Regular", headerFontName: "SFProDisplay-Semibold", bodySize: 11, headerSize: 15) }

    init(id: UUID = UUID(), name: String, accentHex: String, bodyFontName: String, headerFontName: String, bodySize: Double, headerSize: Double,
         templateRaw: String = "classic", pageFormatRaw: String = "usLetter", marginPt: Double = 48, spacingScale: Double = 1.0,
         useGradient: Bool = true) {
        self.id = id
        self.name = name
        self.accentHex = accentHex
        self.bodyFontName = bodyFontName
        self.headerFontName = headerFontName
        self.bodySize = bodySize
        self.headerSize = headerSize
        self.templateRaw = templateRaw
        self.pageFormatRaw = pageFormatRaw
        self.marginPt = marginPt
        self.spacingScale = spacingScale
        self.useGradient = useGradient
    }

    var template: ResumeTemplate {
        get { ResumeTemplate(rawValue: templateRaw) ?? .classic }
        set { templateRaw = newValue.rawValue }
    }

    func duplicated() -> ThemeModel {
        ThemeModel(name: name, accentHex: accentHex, bodyFontName: bodyFontName, headerFontName: headerFontName,
                   bodySize: bodySize, headerSize: headerSize, templateRaw: templateRaw,
                   pageFormatRaw: pageFormatRaw, marginPt: marginPt, spacingScale: spacingScale,
                   useGradient: useGradient)
    }
}

// Free-form block for canvas mode
struct Block: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case text, image }
    var id: UUID = .init()
    var kind: Kind
    var text: String = ""
    var imageData: Data? = nil
    var frame: CGRect = CGRect(x: 48, y: 48, width: 300, height: 24)
    var z: Double = 0
    // Text styling. Added later, so decoding tolerates their absence (see the extension below).
    var fontSize: Double = 14
    var isBold: Bool = false
    var isItalic: Bool = false
    /// 0 = left, 1 = center, 2 = right
    var alignment: Int = 0
    var colorHex: String = "#000000"
}

extension Block {
    private enum CodingKeys: String, CodingKey {
        case id, kind, text, imageData, frame, z, fontSize, isBold, isItalic, alignment, colorHex
    }

    /// Blocks saved by older versions have no styling keys; fall back to defaults.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(kind: try c.decode(Kind.self, forKey: .kind))
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        imageData = try c.decodeIfPresent(Data.self, forKey: .imageData)
        frame = try c.decodeIfPresent(CGRect.self, forKey: .frame) ?? frame
        z = try c.decodeIfPresent(Double.self, forKey: .z) ?? 0
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 14
        isBold = try c.decodeIfPresent(Bool.self, forKey: .isBold) ?? false
        isItalic = try c.decodeIfPresent(Bool.self, forKey: .isItalic) ?? false
        alignment = try c.decodeIfPresent(Int.self, forKey: .alignment) ?? 0
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#000000"
    }
}

