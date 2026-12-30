import UIKit

/// Draws a cover letter as a PDF. The header changes with the style, and the body flows onto
/// extra pages if it's long. Uses TextKit so text is real, selectable PDF text.
enum CoverLetterPDF {

    private static let margin: CGFloat = 64

    static func makeData(_ letter: CoverLetter) -> Data {
        let page = (PDFPageFormat(rawValue: letter.pageFormatRaw) ?? .usLetter).size
        let accent = UIColor(hex: letter.accentHex)
        let style = letter.style
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: page))
        let contentWidth = page.width - margin * 2

        let storage = NSTextStorage(attributedString: bodyText(letter, style: style, accent: accent))
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)

        return renderer.pdfData { ctx in
            var pageNumber = 0
            repeat {
                ctx.beginPage()
                var top = margin
                if pageNumber == 0 { top = drawHeader(letter, style: style, accent: accent, page: page) + 22 }

                let container = NSTextContainer(size: CGSize(width: contentWidth, height: max(60, page.height - margin - top)))
                container.lineFragmentPadding = 0
                layout.addTextContainer(container)

                let range = layout.glyphRange(for: container)
                let origin = CGPoint(x: margin, y: top)
                layout.drawBackground(forGlyphRange: range, at: origin)
                layout.drawGlyphs(forGlyphRange: range, at: origin)

                pageNumber += 1
                if range.length == 0 || NSMaxRange(range) >= layout.numberOfGlyphs { break }
            } while pageNumber < 12
        }
    }

    // MARK: Header

    /// Draws the sender block and returns the y position where it ends.
    private static func drawHeader(_ letter: CoverLetter, style: CoverLetterStyle, accent: UIColor, page: CGSize) -> CGFloat {
        let sender = letter.sender
        let name = sender.fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        let contact = [sender.email, sender.phone, sender.location]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "  •  ")
        let width = page.width - margin * 2

        switch style {
        case .classic:
            let y = margin
            draw(name, font: .systemFont(ofSize: 20, weight: .bold), color: .black, at: CGPoint(x: margin, y: y), width: width)
            draw(contact, font: .systemFont(ofSize: 10), color: .darkGray, at: CGPoint(x: margin, y: y + 28), width: width)
            let line = UIBezierPath()
            line.move(to: CGPoint(x: margin, y: y + 50)); line.addLine(to: CGPoint(x: page.width - margin, y: y + 50))
            UIColor.black.setStroke(); line.lineWidth = 0.6; line.stroke()
            return y + 52

        case .modern:
            let bandHeight: CGFloat = 112
            darker(accent).setFill()
            UIBezierPath(rect: CGRect(x: 0, y: 0, width: page.width, height: bandHeight)).fill()
            draw(name, font: .systemFont(ofSize: 24, weight: .bold), color: .white, at: CGPoint(x: margin, y: 30), width: width)
            draw(contact, font: .systemFont(ofSize: 10), color: UIColor.white.withAlphaComponent(0.9), at: CGPoint(x: margin, y: 66), width: width)
            return bandHeight

        case .executive:
            let y = margin
            draw(name, font: .systemFont(ofSize: 22, weight: .semibold), color: darker(accent, by: 0.15), at: CGPoint(x: margin, y: y), width: width)
            draw(contact, font: .systemFont(ofSize: 10), color: .darkGray, at: CGPoint(x: margin, y: y + 30), width: width)
            darker(accent, by: 0.15).setFill()
            UIBezierPath(rect: CGRect(x: margin, y: y + 52, width: width, height: 2)).fill()
            return y + 54
        }
    }

    private static func draw(_ text: String, font: UIFont, color: UIColor, at point: CGPoint, width: CGFloat) {
        guard !text.isEmpty else { return }
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        (text as NSString).draw(with: CGRect(x: point.x, y: point.y, width: width, height: 40),
                                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                attributes: attrs, context: nil)
    }

    /// A deeper shade of the accent so white text stays readable on it.
    private static func darker(_ color: UIColor, by amount: CGFloat = 0.35) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: r * (1 - amount), green: g * (1 - amount), blue: b * (1 - amount), alpha: 1)
    }

    // MARK: Body

    private static func bodyText(_ letter: CoverLetter, style: CoverLetterStyle, accent: UIColor) -> NSAttributedString {
        let font: UIFont = style == .classic
            ? (UIFont(name: "Georgia", size: 11.5) ?? .systemFont(ofSize: 11.5))
            : .systemFont(ofSize: 11)
        let bold = UIFont.systemFont(ofSize: font.pointSize, weight: .semibold)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3.5
        paragraph.paragraphSpacing = 10
        paragraph.lineBreakMode = .byWordWrapping

        let base: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black, .paragraphStyle: paragraph]
        let result = NSMutableAttributedString()
        func add(_ text: String, attrs: [NSAttributedString.Key: Any]? = nil) {
            result.append(NSAttributedString(string: text + "\n", attributes: attrs ?? base))
        }

        add(letter.date.formatted(date: .long, time: .omitted), attrs: base)

        let manager = letter.hiringManager.trimmingCharacters(in: .whitespacesAndNewlines)
        let company = letter.companyName.trimmingCharacters(in: .whitespacesAndNewlines)
        let role = letter.role.trimmingCharacters(in: .whitespacesAndNewlines)
        var recipient = [manager.isEmpty ? "Hiring Manager" : manager]
        if !company.isEmpty { recipient.append(company) }
        let tight = NSMutableParagraphStyle()
        tight.lineSpacing = 2
        add(recipient.joined(separator: "\n"), attrs: [.font: font, .foregroundColor: UIColor.black, .paragraphStyle: tight])

        if !role.isEmpty {
            add("Re: \(role)", attrs: [.font: bold, .foregroundColor: style == .classic ? UIColor.black : darker(accent, by: 0.15), .paragraphStyle: paragraph])
        }

        add(manager.isEmpty ? "Dear Hiring Manager," : "Dear \(manager),")

        let paragraphs = letter.body.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        for p in paragraphs { add(p) }

        add("Sincerely,")
        let signature = letter.sender.fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !signature.isEmpty {
            add(signature, attrs: [.font: bold, .foregroundColor: UIColor.black, .paragraphStyle: paragraph])
        }
        return result
    }
}
