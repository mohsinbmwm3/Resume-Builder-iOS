import UIKit

/// Attributed-string builders for PDF text. Every builder takes a `ResumeStyle`,
/// so fonts, sizes and colors follow the resume's theme, template and column.
enum Attr {
    private static func paragraph(centered: Bool = false, lineSpacing: CGFloat = 0) -> NSMutableParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.lineBreakMode = .byWordWrapping
        p.alignment = centered ? .center : .left
        p.lineSpacing = lineSpacing
        return p
    }

    static func name(_ text: String, style: ResumeStyle, centered: Bool) -> NSAttributedString {
        let shown = style.template.uppercaseName ? text.uppercased() : text
        return NSAttributedString(string: shown, attributes: [
            .font: style.font(style.nameSize, weight: style.template.nameWeight),
            .foregroundColor: style.nameColor,
            .kern: style.template.nameKern,
            .paragraphStyle: paragraph(centered: centered)
        ])
    }

    static func headline(_ text: String, style: ResumeStyle, centered: Bool) -> NSAttributedString {
        if style.template.uppercaseHeadline {
            return NSAttributedString(string: text.uppercased(), attributes: [
                .font: style.font(style.headlineSize * 0.78, weight: .medium),
                .foregroundColor: style.muted,
                .kern: style.template.headlineKern,
                .paragraphStyle: paragraph(centered: centered)
            ])
        }
        return NSAttributedString(string: text, attributes: [
            .font: style.font(style.headlineSize, weight: .medium),
            .foregroundColor: style.ink,
            .paragraphStyle: paragraph(centered: centered)
        ])
    }

    static func section(_ text: String, style: ResumeStyle) -> NSAttributedString {
        let upper = style.template.uppercaseSections || style.onDark
        let isPlain = style.template == .plain && !style.onDark
        return NSAttributedString(string: upper ? text.uppercased() : text, attributes: [
            .font: style.font(isPlain ? style.sectionSize + 1 : style.sectionSize, weight: isPlain ? .bold : .semibold),
            .foregroundColor: style.sectionColor,
            .kern: style.onDark ? 0.8 : style.template.sectionKern,
            .paragraphStyle: paragraph()
        ])
    }

    static func entryTitle(_ text: String, style: ResumeStyle) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: style.font(style.bodySize, weight: .semibold),
            .foregroundColor: style.ink,
            .paragraphStyle: paragraph()
        ])
    }

    static func entryDates(_ text: String, style: ResumeStyle) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: style.font(style.bodySize),
            .foregroundColor: style.muted
        ])
    }

    static func entrySubtitle(_ text: String, style: ResumeStyle) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: style.font(style.bodySize, italic: true),
            .foregroundColor: style.ink,
            .paragraphStyle: paragraph()
        ])
    }

    static func entryLocation(_ text: String, style: ResumeStyle) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: style.font(style.bodySize),
            .foregroundColor: style.muted
        ])
    }

    /// Body paragraph (summary text, free-form text blocks, sidebar lines).
    static func body(_ text: String, style: ResumeStyle) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: style.font(style.bodySize),
            .foregroundColor: style.ink,
            .paragraphStyle: paragraph(lineSpacing: style.gap(2))
        ])
    }

    /// Bullet text only. The glyph is drawn separately so wrapped lines hang under the text.
    static func bulletText(_ text: String, style: ResumeStyle) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: style.font(style.bodySize),
            .foregroundColor: style.ink,
            .paragraphStyle: paragraph(lineSpacing: style.gap(1.5))
        ])
    }

    static func bulletGlyph(style: ResumeStyle) -> NSAttributedString {
        NSAttributedString(string: "•", attributes: [
            .font: style.font(style.bodySize),
            .foregroundColor: style.ink
        ])
    }

    /// Small single-style text (contact rows, footers, sidebar contact lines).
    static func inline(_ text: String, style: ResumeStyle, color: UIColor, underline: Bool = false) -> NSAttributedString {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: style.font(style.smallSize),
            .foregroundColor: color,
            .paragraphStyle: paragraph()
        ]
        if underline { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        return NSAttributedString(string: text, attributes: attributes)
    }
}
