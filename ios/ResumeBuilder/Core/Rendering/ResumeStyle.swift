import UIKit

/// How a section title is decorated.
enum SectionDecoration {
    case rule        // full-width line under the title
    case shortRule   // short line under the title
    case bar         // accent bar beside the title, short line under it
    case filledBar   // title sits on a full-width tinted bar
    case none        // title only
}

enum TemplateCategory {
    case color
    case simple   // black and white
}

/// Visual templates. Each one is a set of traits that the PDF renderer reads.
/// The live preview and thumbnails show that same PDF, so every template works everywhere.
enum ResumeTemplate: String, CaseIterable, Identifiable {
    // Color
    case modern, accent, banner, sidebar, ribbon, profile, timeline, spotlight
    // Black and white
    case classic, compact, plain, elegant, concise, executive

    var id: String { rawValue }

    static var colorTemplates: [ResumeTemplate] { allCases.filter { $0.category == .color } }
    static var simpleTemplates: [ResumeTemplate] { allCases.filter { $0.category == .simple } }

    var displayName: String {
        switch self {
        case .classic: return "Classic"
        case .modern: return "Modern"
        case .compact: return "Compact"
        case .plain: return "Plain"
        case .accent: return "Accent"
        case .banner: return "Banner"
        case .sidebar: return "Sidebar"
        case .ribbon: return "Ribbon"
        case .profile: return "Profile"
        case .elegant: return "Elegant"
        case .timeline: return "Timeline"
        case .spotlight: return "Skills first"
        case .concise: return "Concise"
        case .executive: return "Executive"
        }
    }

    // MARK: Capabilities (what the editor offers for this template)

    var category: TemplateCategory {
        switch self {
        case .modern, .accent, .banner, .sidebar, .ribbon, .profile, .timeline, .spotlight: return .color
        case .classic, .compact, .plain, .elegant, .concise, .executive: return .simple
        }
    }

    /// Black and white templates ignore the accent color.
    var supportsColor: Bool { category == .color }

    /// Has a filled area (header, band or sidebar), so the gradient option applies.
    var usesFill: Bool {
        switch self {
        case .banner, .sidebar, .ribbon, .profile: return true
        default: return false
        }
    }

    /// Has a spot for a profile photo.
    var supportsPhoto: Bool {
        switch self {
        case .sidebar, .ribbon, .profile: return true
        default: return false
        }
    }

    // MARK: Layout

    var isTwoColumn: Bool {
        switch self {
        case .sidebar, .ribbon, .profile, .elegant: return true
        default: return false
        }
    }

    /// The left column is filled with the accent (gradient or solid) and uses light text.
    var sidebarFilled: Bool { self == .sidebar || self == .ribbon }

    /// The name sits above the right column only. Otherwise it spans the full page width.
    var headerInColumn: Bool { self == .sidebar || self == .ribbon }

    /// Skill groups are drawn as rounded cards.
    var usesSkillPills: Bool { self == .sidebar }

    var sidebarFraction: CGFloat {
        switch self {
        case .sidebar: return 0.32
        case .ribbon: return 0.33
        case .profile: return 0.34
        default: return 0.30
        }
    }

    // MARK: Look

    var usesSerif: Bool { self == .compact || self == .executive }

    var centeredHeader: Bool {
        switch self {
        case .compact, .plain, .banner, .elegant, .executive: return true
        default: return false
        }
    }

    /// Draws a dotted timeline beside Experience (single-column templates).
    var usesTimeline: Bool { self == .timeline }

    /// Puts Skills right after the Summary, ahead of Experience. Good for career changers and new graduates.
    var skillsFirst: Bool { self == .spotlight }

    var accentName: Bool { self == .modern || self == .timeline }
    var grayName: Bool { self == .accent }
    var uppercaseName: Bool { self == .accent || self == .elegant || self == .executive }
    var accentContact: Bool { self == .accent }

    var nameWeight: UIFont.Weight { self == .elegant ? .light : .bold }

    var nameKern: CGFloat {
        switch self {
        case .elegant: return 3
        case .executive: return 2
        case .accent: return 0.6
        default: return 0
        }
    }

    var uppercaseHeadline: Bool { self == .elegant }
    var headlineKern: CGFloat { self == .elegant ? 2 : 0 }

    var accentSections: Bool {
        self == .modern || self == .accent || self == .profile || self == .ribbon || self == .timeline || self == .spotlight
    }

    var sectionDecoration: SectionDecoration {
        switch self {
        case .classic, .modern, .compact, .profile, .elegant, .timeline, .executive: return .rule
        case .plain, .accent: return .none
        case .banner, .sidebar, .spotlight: return .bar
        case .concise: return .shortRule
        case .ribbon: return .filledBar
        }
    }

    var uppercaseSections: Bool { self != .plain }

    /// A thin rule under the header block (single-column templates).
    var headerRule: Bool { self == .plain || self == .accent || self == .concise || self == .executive }

    /// A tinted band behind the header, running to the page edges (single-column).
    var headerBand: Bool { self == .banner }

    var sectionKern: CGFloat {
        switch self {
        case .modern: return 1.2
        case .accent: return 0.5
        case .elegant: return 1.0
        case .executive: return 1.4
        case .plain: return 0
        default: return 0.6
        }
    }

    var spacingFactor: CGFloat {
        switch self {
        case .compact: return 0.8
        case .concise: return 0.78
        case .executive: return 1.05
        case .plain: return 0.95
        default: return 1.0
        }
    }
}

/// Everything the renderer needs to draw a resume: fonts, colors, metrics.
/// Colors are fixed (not dynamic) so a PDF looks the same regardless of the device's appearance.
struct ResumeStyle {
    var template: ResumeTemplate
    var accent: UIColor
    var bodySize: CGFloat
    var margin: CGFloat
    var spacing: CGFloat
    var pageFormat: PDFPageFormat
    var useGradient: Bool
    /// True while drawing on a filled sidebar, which flips text to light colors.
    var onDark: Bool = false

    static let paperInk = UIColor(white: 0.07, alpha: 1)
    static let paperMuted = UIColor(white: 0.35, alpha: 1)
    static let neutralRule = UIColor(white: 0.55, alpha: 1)

    /// Bullet glyph x-offset and text x-offset from the column's left edge (hanging indent).
    static let bulletIndent: CGFloat = 6
    static let bulletTextOffset: CGFloat = 16

    static let fallback = ResumeStyle(template: .classic, accentHex: "#4F46E5", bodySize: 11,
                                      margin: 48, spacing: 1, pageFormat: .usLetter)

    init(template: ResumeTemplate, accentHex: String, bodySize: Double, margin: Double, spacing: Double,
         pageFormat: PDFPageFormat, useGradient: Bool = true) {
        self.template = template
        self.accent = UIColor(hex: accentHex)
        self.bodySize = CGFloat(min(max(bodySize, 9), 13))
        self.margin = CGFloat(min(max(margin, 24), 72))
        self.spacing = CGFloat(min(max(spacing, 0.6), 1.6))
        self.pageFormat = pageFormat
        self.useGradient = useGradient
    }

    init(theme: ThemeModel) {
        self.init(template: theme.template,
                  accentHex: theme.accentHex,
                  bodySize: theme.bodySize,
                  margin: theme.marginPt,
                  spacing: theme.spacingScale,
                  pageFormat: PDFPageFormat(rawValue: theme.pageFormatRaw) ?? .usLetter,
                  useGradient: theme.useGradient)
    }

    /// A stable description of every visual setting. Used as a cache key.
    var signature: String {
        // Black and white templates ignore color, so the accent doesn't change their render.
        let colorPart = template.supportsColor ? "\(accent.hexString)|\(useGradient)" : "bw"
        return "\(template.rawValue)|\(colorPart)|\(bodySize)|\(margin)|\(spacing)|\(pageFormat.rawValue)"
    }

    // MARK: Sizes
    var nameSize: CGFloat { bodySize * 2.0 }
    var headlineSize: CGFloat { bodySize * 1.2 }
    var sectionSize: CGFloat { bodySize * 1.05 }
    var smallSize: CGFloat { max(8, bodySize - 1) }

    // MARK: Geometry
    var pageHeight: CGFloat { pageFormat.size.height }
    var contentWidth: CGFloat { pageFormat.size.width - margin * 2 }
    var sidebarWidth: CGFloat { pageFormat.size.width * template.sidebarFraction }
    var columnPadding: CGFloat { max(18, margin * 0.5) }

    /// Scales a base gap (in points) by the user's spacing setting and the template's density.
    func gap(_ base: CGFloat) -> CGFloat { base * spacing * template.spacingFactor }

    // MARK: Colors

    /// The accent, darkened if needed so text in it stays readable on white.
    var accentText: UIColor { accent.readableDark(maxLuminance: 0.28) }

    var ink: UIColor { onDark ? .white : Self.paperInk }

    var muted: UIColor { onDark ? UIColor(white: 1, alpha: 0.78) : Self.paperMuted }

    var linkColor: UIColor {
        if onDark { return .white }
        return template.supportsColor ? accentText : Self.paperInk
    }

    /// Black and white templates underline links so they still read as links.
    var underlineLinks: Bool { !template.supportsColor && !onDark }

    var contactColor: UIColor {
        if onDark { return muted }
        return template.accentContact ? accentText : Self.paperMuted
    }

    var nameColor: UIColor {
        if onDark { return .white }
        if template.accentName { return accentText }
        if template.grayName { return UIColor(white: 0.33, alpha: 1) }
        return Self.paperInk
    }

    var sectionColor: UIColor {
        if onDark { return .white }
        return template.accentSections ? accentText : Self.paperInk
    }

    var ruleColor: UIColor {
        if onDark { return UIColor(white: 1, alpha: 0.6) }
        return template.accentSections ? accentText : Self.neutralRule
    }

    var barColor: UIColor { template.supportsColor ? accentText : Self.paperInk }

    /// Two stops for dark fills (sidebars, the Profile header). Equal stops mean a solid fill.
    var fillColors: [UIColor] {
        if useGradient {
            return [accent.readableDark(maxLuminance: 0.22), accent.readableDark(maxLuminance: 0.09)]
        }
        let solid = accent.readableDark(maxLuminance: 0.15)
        return [solid, solid]
    }

    /// Two stops for light tinted bands behind dark text (Banner, Sidebar's name band).
    var bandColors: [UIColor] {
        if useGradient {
            return [accent.tinted(0.80), accent.tinted(0.93)]
        }
        let solid = accent.tinted(0.88)
        return [solid, solid]
    }

    /// A light wash behind Ribbon's section titles.
    var titleBarFill: UIColor { accent.tinted(0.84) }

    var pillFill: UIColor { UIColor(white: 1, alpha: 0.9) }

    func onSidebar() -> ResumeStyle {
        var s = self
        s.onDark = true
        return s
    }

    func onPaper() -> ResumeStyle {
        var s = self
        s.onDark = false
        return s
    }

    // MARK: Fonts
    func font(_ size: CGFloat, weight: UIFont.Weight = .regular, italic: Bool = false) -> UIFont {
        var f = UIFont.systemFont(ofSize: size, weight: weight)
        if template.usesSerif, let d = f.fontDescriptor.withDesign(.serif) {
            f = UIFont(descriptor: d, size: size)
        }
        if italic, let d = f.fontDescriptor.withSymbolicTraits(.traitItalic) {
            f = UIFont(descriptor: d, size: size)
        }
        return f
    }
}

extension UIColor {
    /// Parses "#RRGGBB". Falls back to the default accent on bad input.
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var value: UInt64 = 0
        guard s.count == 6, Scanner(string: s).scanHexInt64(&value) else {
            self.init(red: 79 / 255, green: 70 / 255, blue: 229 / 255, alpha: 1)
            return
        }
        self.init(red: CGFloat((value >> 16) & 0xFF) / 255,
                  green: CGFloat((value >> 8) & 0xFF) / 255,
                  blue: CGFloat(value & 0xFF) / 255,
                  alpha: 1)
    }

    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    /// Same hue, less brightness. `amount` 0...1.
    func darkened(_ amount: CGFloat) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getHue(&h, saturation: &s, brightness: &b, alpha: &a) else { return self }
        return UIColor(hue: h, saturation: s, brightness: max(0, b * (1 - amount)), alpha: a)
    }

    /// Mixes toward white. `amount` 0 keeps the color, 1 is white.
    func tinted(_ amount: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: r + (1 - r) * amount,
                       green: g + (1 - g) * amount,
                       blue: b + (1 - b) * amount,
                       alpha: 1)
    }

    /// Rough perceived brightness, 0 (black) to 1 (white).
    var luminance: CGFloat {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    /// Darkens in small steps until the color is no brighter than `maxLuminance`.
    /// Keeps light accents (yellow, orange) usable behind white text.
    func readableDark(maxLuminance: CGFloat) -> UIColor {
        var color = self
        var steps = 0
        while color.luminance > maxLuminance, steps < 12 {
            color = color.darkened(0.1)
            steps += 1
        }
        return color
    }
}
