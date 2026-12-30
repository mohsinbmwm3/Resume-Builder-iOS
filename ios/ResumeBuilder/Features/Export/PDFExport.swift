import UIKit

enum PDFExportError: Error { case renderFailed }

enum PDFPageFormat: String, CaseIterable, Identifiable {
    case usLetter   // 8.5 x 11 in @ 72 dpi
    case a4         // 210 x 297 mm @ 72 dpi

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .usLetter: return "US Letter"
        case .a4: return "A4"
        }
    }

    var size: CGSize {
        switch self {
        case .usLetter: return CGSize(width: 612, height: 792)
        case .a4:       return CGSize(width: 595, height: 842)
        }
    }
}

/// The one renderer. Export, the live preview and the thumbnails all call `makeData`,
/// so a template only has to be built here.
enum PDFExport {
    private static let drawOptions: NSStringDrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
    private static let timelineInset: CGFloat = 18
    private static let timelineLineX: CGFloat = 5

    /// Public entry for export. Uses the resume's own paper size unless `pageFormat` overrides it.
    static func makePDF(resume: Resume, pageFormat: PDFPageFormat? = nil) throws -> Data {
        var style = ResumeStyle(theme: resume.theme)
        if let pageFormat { style.pageFormat = pageFormat }

        switch resume.layoutMode {
        case .structured:
            return makeData(document: ResumeDocument(resume: resume), style: style, title: resume.title)
        case .freeform:
            return makeFreeformPDF(resume, style: style)
        }
    }

    /// Renders a structured resume to PDF data.
    static func makeData(document: ResumeDocument, style: ResumeStyle, title: String) -> Data {
        let size = style.pageFormat.size
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: title,
            kCGPDFContextAuthor as String: document.name,
            kCGPDFContextCreator as String: "Resume Builder"
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size), format: format)

        let layout: PageLayout
        if style.template.isTwoColumn {
            layout = twoColumnLayout(document, style: style)
        } else {
            layout = singleColumnLayout(document, style: style)
        }

        return renderer.pdfData { ctx in
            for index in 0..<layout.pageCount {
                ctx.beginPage()
                layout.drawPage(index, ctx)
            }
        }
    }

    // MARK: - Types

    private struct Column {
        let x: CGFloat
        let width: CGFloat
    }

    /// One measured, drawable unit (a heading, an entry, a bullet…).
    private struct LaidOutItem {
        let spaceBefore: CGFloat
        let height: CGFloat
        /// If true, this item is never left alone at the bottom of a page without the item after it.
        let keepWithNext: Bool
        /// Placed at the very top edge of the first page (used by full-width header bands).
        var bleedsToTop: Bool = false
        /// Draws at the given top-left y.
        let draw: (_ y: CGFloat, _ ctx: UIGraphicsPDFRendererContext) -> Void
    }

    private struct Placement {
        let item: LaidOutItem
        let y: CGFloat
    }

    private struct PageLayout {
        let pageCount: Int
        let drawPage: (_ index: Int, _ ctx: UIGraphicsPDFRendererContext) -> Void
    }

    private struct Token {
        let text: String
        let url: URL?
    }

    // MARK: - Measuring

    private static func textHeight(_ attr: NSAttributedString, width: CGFloat) -> CGFloat {
        let rect = attr.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                     options: drawOptions, context: nil)
        return ceil(rect.height)
    }

    // MARK: - Page layouts

    private static func singleColumnLayout(_ doc: ResumeDocument, style: ResumeStyle) -> PageLayout {
        let pageSize = style.pageFormat.size
        let column = Column(x: style.margin, width: style.contentWidth)

        var items: [LaidOutItem] = []
        items.append(singleColumnHeader(doc, style: style, column: column))
        if style.template.headerRule {
            items.append(ruleItem(column: column, color: UIColor(white: 0.45, alpha: 1), before: style.gap(8)))
        }
        items.append(contentsOf: bodyItems(doc.blocks(for: style.template), style: style, column: column,
                                           decoration: style.template.sectionDecoration,
                                           timeline: style.template.usesTimeline))

        let pages = paginate(items, firstTop: style.margin, top: style.margin, bottom: style.pageHeight - style.margin)

        return PageLayout(pageCount: pages.count) { index, ctx in
            for placement in pages[index] { placement.item.draw(placement.y, ctx) }
            drawFooter(index: index, count: pages.count, name: doc.name, style: style, centerX: pageSize.width / 2)
        }
    }

    /// Sidebar, Ribbon, Profile and Elegant. A left column of contact, skills and education,
    /// and a right column for everything else.
    private static func twoColumnLayout(_ doc: ResumeDocument, style: ResumeStyle) -> PageLayout {
        let template = style.template
        let pageSize = style.pageFormat.size
        let sideWidth = style.sidebarWidth
        let pad = style.columnPadding
        let filled = template.sidebarFilled
        let top = style.margin * 0.8
        let bottom = style.pageHeight - style.margin

        let leftColumn: Column
        let rightColumn: Column
        if filled {
            leftColumn = Column(x: pad, width: sideWidth - pad * 2)
            rightColumn = Column(x: sideWidth + pad, width: pageSize.width - sideWidth - pad * 2)
        } else {
            leftColumn = Column(x: style.margin, width: sideWidth - style.margin - pad * 0.5)
            rightColumn = Column(x: sideWidth + pad, width: pageSize.width - sideWidth - pad - style.margin)
        }

        let leftStyle = filled ? style.onSidebar() : style
        let leftDecoration: SectionDecoration = filled ? .shortRule : .rule

        // Header: above the right column only, or across the full page.
        var fullHeader: LaidOutItem?
        var fullHeaderY: CGFloat = 0
        var firstTop = top
        var rightItems: [LaidOutItem] = []

        if template.headerInColumn {
            if template == .sidebar {
                rightItems.append(sidebarHeaderBand(doc, style: style, column: rightColumn, sideWidth: sideWidth, top: top))
            } else {
                let parts = headerParts(doc, style: style, column: rightColumn, centered: false, includeContact: false)
                rightItems.append(composite(parts, topPad: 0, bottomPad: 0, keepWithNext: true, bleeds: false, background: nil))
            }
        } else {
            let built = fullWidthHeader(doc, style: style)
            fullHeader = built.item
            fullHeaderY = built.y
            firstTop = built.y + built.item.height + style.gap(14)
        }

        // Left column.
        var leftItems: [LaidOutItem] = []
        if filled, template.supportsPhoto, let photo = doc.photoData {
            leftItems.append(sidebarPhotoItem(photo, column: leftColumn))
        }
        leftItems.append(contentsOf: contactItems(doc, style: leftStyle, column: leftColumn, decoration: leftDecoration))
        let sidebarBlocks = doc.blocks.filter { $0.kind.isSidebarKind }
        leftItems.append(contentsOf: sidebarBlockItems(sidebarBlocks, style: style, column: leftColumn,
                                                       filled: filled, pills: template.usesSkillPills,
                                                       decoration: leftDecoration))

        // Right column.
        let mainBlocks = doc.blocks.filter { !$0.kind.isSidebarKind }
        rightItems.append(contentsOf: bodyItems(mainBlocks, style: style, column: rightColumn,
                                                decoration: template.sectionDecoration, timeline: template == .sidebar))

        let leftPages = paginate(leftItems, firstTop: firstTop, top: top, bottom: bottom)
        let rightPages = paginate(rightItems, firstTop: firstTop, top: top, bottom: bottom)
        let count = max(leftPages.count, rightPages.count)
        let footerCenter = sideWidth + (pageSize.width - sideWidth) / 2

        let header = fullHeader
        let headerY = fullHeaderY
        let dividerFirstTop = firstTop - style.gap(6)
        let fillColors = style.fillColors
        let hasDivider = template == .elegant
        let dividerX = sideWidth + pad * 0.25

        return PageLayout(pageCount: count) { index, ctx in
            let g = ctx.cgContext

            if filled {
                fillBackground(ctx, rect: CGRect(x: 0, y: 0, width: sideWidth, height: pageSize.height), colors: fillColors)
            }
            if index == 0, let header {
                header.draw(headerY, ctx)
            }
            if hasDivider {
                g.setStrokeColor(UIColor(white: 0.75, alpha: 1).cgColor)
                g.setLineWidth(0.75)
                g.move(to: CGPoint(x: dividerX, y: index == 0 ? dividerFirstTop : top))
                g.addLine(to: CGPoint(x: dividerX, y: bottom))
                g.strokePath()
            }

            if index < leftPages.count {
                for placement in leftPages[index] { placement.item.draw(placement.y, ctx) }
            }
            if index < rightPages.count {
                for placement in rightPages[index] { placement.item.draw(placement.y, ctx) }
            }
            drawFooter(index: index, count: count, name: doc.name, style: style, centerX: footerCenter)
        }
    }

    private static func drawFooter(index: Int, count: Int, name: String, style: ResumeStyle, centerX: CGFloat) {
        guard count > 1 else { return }
        let text = "\(name) · Page \(index + 1) of \(count)"
        let footer = Attr.inline(text, style: style.onPaper(), color: ResumeStyle.paperMuted)
        let size = footer.size()
        footer.draw(at: CGPoint(x: centerX - size.width / 2,
                                y: style.pageHeight - style.margin / 2 - size.height / 2))
    }

    // MARK: - Drawing helpers

    /// Fills a rectangle with a diagonal gradient. Two equal colors give a solid fill.
    private static func fillBackground(_ ctx: UIGraphicsPDFRendererContext, rect: CGRect, colors: [UIColor]) {
        let g = ctx.cgContext
        guard let first = colors.first else { return }

        g.saveGState()
        g.clip(to: rect)
        if colors.count >= 2 {
            let cgColors = colors.map { $0.cgColor } as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cgColors, locations: nil) {
                g.drawLinearGradient(gradient,
                                     start: CGPoint(x: rect.minX, y: rect.minY),
                                     end: CGPoint(x: rect.maxX, y: rect.maxY),
                                     options: [])
            }
        } else {
            g.setFillColor(first.cgColor)
            g.fill(rect)
        }
        g.restoreGState()
    }

    /// Draws a photo cropped to a circle, filling it without distortion, with a thin ring.
    private static func drawCircularPhoto(_ image: UIImage, center: CGPoint, diameter: CGFloat, ring: UIColor,
                                          ctx: UIGraphicsPDFRendererContext) {
        let g = ctx.cgContext
        let rect = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)

        g.saveGState()
        UIBezierPath(ovalIn: rect).addClip()
        let scale = max(diameter / image.size.width, diameter / image.size.height)
        let w = image.size.width * scale
        let h = image.size.height * scale
        image.draw(in: CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h))
        g.restoreGState()

        g.setStrokeColor(ring.cgColor)
        g.setLineWidth(2.5)
        g.strokeEllipse(in: rect.insetBy(dx: 1.25, dy: 1.25))
    }

    // MARK: - Headers

    private static func headerParts(_ doc: ResumeDocument, style: ResumeStyle, column: Column,
                                    centered: Bool, includeContact: Bool) -> [LaidOutItem] {
        var parts: [LaidOutItem] = []
        parts.append(textItem(Attr.name(doc.name, style: style, centered: centered),
                              column: column, before: 0, keep: true))

        if !doc.headline.isEmpty {
            parts.append(textItem(Attr.headline(doc.headline, style: style, centered: centered),
                                  column: column, before: style.gap(style.template.uppercaseHeadline ? 6 : 2), keep: true))
        }

        if includeContact {
            let mailURL = doc.email.flatMap { URL(string: "mailto:\($0)") }
            let contactTokens = doc.contactParts.map { Token(text: $0, url: $0 == doc.email ? mailURL : nil) }
            if let row = inlineRow(contactTokens, style: style, column: column, centered: centered,
                                   before: style.gap(4), plainColor: style.contactColor) {
                parts.append(row)
            }

            let linkTokens = doc.links.map { Token(text: $0.label, url: $0.url) }
            if let row = inlineRow(linkTokens, style: style, column: column, centered: centered,
                                   before: style.gap(2), plainColor: style.contactColor) {
                parts.append(row)
            }
        }
        return parts
    }

    private static func singleColumnHeader(_ doc: ResumeDocument, style: ResumeStyle, column: Column) -> LaidOutItem {
        let centered = style.template.centeredHeader
        let parts = headerParts(doc, style: style, column: column, centered: centered, includeContact: true)

        guard style.template.headerBand else {
            return composite(parts, topPad: 0, bottomPad: 0, keepWithNext: true, bleeds: false, background: nil)
        }

        let pageWidth = style.pageFormat.size.width
        let colors = style.bandColors
        return composite(parts, topPad: style.margin * 0.6, bottomPad: style.gap(10), keepWithNext: true, bleeds: true) { y, height, ctx in
            fillBackground(ctx, rect: CGRect(x: 0, y: y, width: pageWidth, height: height), colors: colors)
        }
    }

    /// Sidebar template: a tinted band above the right column.
    private static func sidebarHeaderBand(_ doc: ResumeDocument, style: ResumeStyle, column: Column,
                                          sideWidth: CGFloat, top: CGFloat) -> LaidOutItem {
        let parts = headerParts(doc, style: style, column: column, centered: true, includeContact: false)
        let pageWidth = style.pageFormat.size.width
        let colors = style.bandColors
        return composite(parts, topPad: top, bottomPad: style.gap(12), keepWithNext: true, bleeds: true) { y, height, ctx in
            fillBackground(ctx, rect: CGRect(x: sideWidth, y: y, width: pageWidth - sideWidth, height: height), colors: colors)
        }
    }

    /// Header that spans both columns. Returns the item and the y it is drawn at.
    private static func fullWidthHeader(_ doc: ResumeDocument, style: ResumeStyle) -> (item: LaidOutItem, y: CGFloat) {
        if style.template == .profile {
            return (profileHeader(doc, style: style), 0)
        }
        return (elegantHeader(doc, style: style), style.margin)
    }

    /// Elegant: wide-spaced centered name, small caps headline, thin rule. Black and white.
    private static func elegantHeader(_ doc: ResumeDocument, style: ResumeStyle) -> LaidOutItem {
        let column = Column(x: style.margin, width: style.contentWidth)
        var parts = headerParts(doc, style: style, column: column, centered: true, includeContact: false)
        parts.append(ruleItem(column: column, color: UIColor(white: 0.3, alpha: 1), before: style.gap(10)))
        return composite(parts, topPad: 0, bottomPad: 0, keepWithNext: true, bleeds: false, background: nil)
    }

    /// Profile: a full-width gradient header with a round photo beside the name.
    private static func profileHeader(_ doc: ResumeDocument, style: ResumeStyle) -> LaidOutItem {
        let pageWidth = style.pageFormat.size.width
        let topPad = style.margin * 0.7
        let bottomPad = style.margin * 0.5
        let photoSize: CGFloat = doc.photoData == nil ? 0 : 84
        let textX = style.margin + (photoSize > 0 ? photoSize + 20 : 0)
        let textColumn = Column(x: textX, width: pageWidth - textX - style.margin)
        let light = style.onSidebar()

        var parts: [LaidOutItem] = []
        parts.append(textItem(Attr.name(doc.name, style: light, centered: false), column: textColumn, before: 0, keep: true))
        if !doc.headline.isEmpty {
            parts.append(textItem(Attr.headline(doc.headline, style: light, centered: false),
                                  column: textColumn, before: style.gap(2), keep: true))
        }
        let stack = composite(parts, topPad: 0, bottomPad: 0, keepWithNext: true, bleeds: false, background: nil)

        let contentHeight = max(photoSize, stack.height)
        let total = topPad + contentHeight + bottomPad
        let colors = style.fillColors
        let photoData = doc.photoData
        let margin = style.margin

        return LaidOutItem(spaceBefore: 0, height: total, keepWithNext: true, bleedsToTop: true) { y, ctx in
            fillBackground(ctx, rect: CGRect(x: 0, y: y, width: pageWidth, height: total), colors: colors)

            if photoSize > 0, let photoData, let image = UIImage(data: photoData) {
                let center = CGPoint(x: margin + photoSize / 2, y: y + topPad + contentHeight / 2)
                drawCircularPhoto(image, center: center, diameter: photoSize, ring: .white, ctx: ctx)
            }
            stack.draw(y + topPad + (contentHeight - stack.height) / 2, ctx)
        }
    }

    /// Stacks several items into one, optionally with a background drawn first.
    private static func composite(_ parts: [LaidOutItem], topPad: CGFloat, bottomPad: CGFloat,
                                  spaceBefore: CGFloat = 0, keepWithNext: Bool, bleeds: Bool,
                                  background: ((_ y: CGFloat, _ height: CGFloat, _ ctx: UIGraphicsPDFRendererContext) -> Void)?) -> LaidOutItem {
        var offsets: [CGFloat] = []
        var cursor = topPad
        for (index, part) in parts.enumerated() {
            if index > 0 { cursor += part.spaceBefore }
            offsets.append(cursor)
            cursor += part.height
        }
        let total = cursor + bottomPad

        return LaidOutItem(spaceBefore: spaceBefore, height: total, keepWithNext: keepWithNext, bleedsToTop: bleeds) { y, ctx in
            background?(y, total, ctx)
            for (index, part) in parts.enumerated() {
                part.draw(y + offsets[index], ctx)
            }
        }
    }

    // MARK: - Body

    private static func bodyItems(_ blocks: [ResumeDocument.Block], style: ResumeStyle, column: Column,
                                  decoration: SectionDecoration, timeline: Bool) -> [LaidOutItem] {
        var items: [LaidOutItem] = []

        for block in blocks {
            items.append(sectionItem(block.title, style: style, column: column, decoration: decoration))
            let useTimeline = timeline && block.kind == .experience

            for (index, node) in block.nodes.enumerated() {
                switch node {
                case .section:
                    break

                case .entry(let title, let subtitle, let dates, let location):
                    var nextIsBullet = false
                    if index + 1 < block.nodes.count, case .bullet = block.nodes[index + 1] { nextIsBullet = true }
                    if let entry = entryItem(title: title, subtitle: subtitle, dates: dates, location: location,
                                             style: style, column: column, keepWithNext: nextIsBullet, timeline: useTimeline) {
                        items.append(entry)
                    }

                case .paragraph(let text):
                    items.append(textItem(Attr.body(text, style: style), column: column, before: style.gap(2), keep: false))

                case .bullet(let text):
                    items.append(bulletItem(text, style: style, column: column, timeline: useTimeline))
                }
            }
        }
        return items
    }

    private static func textItem(_ attr: NSAttributedString, column: Column, before: CGFloat, keep: Bool) -> LaidOutItem {
        let h = textHeight(attr, width: column.width)
        return LaidOutItem(spaceBefore: before, height: h, keepWithNext: keep) { y, _ in
            attr.draw(with: CGRect(x: column.x, y: y, width: column.width, height: h), options: drawOptions, context: nil)
        }
    }

    private static func ruleItem(column: Column, color: UIColor, before: CGFloat) -> LaidOutItem {
        let thickness: CGFloat = 0.75
        return LaidOutItem(spaceBefore: before, height: thickness, keepWithNext: false) { y, ctx in
            let g = ctx.cgContext
            g.setStrokeColor(color.cgColor)
            g.setLineWidth(thickness)
            g.move(to: CGPoint(x: column.x, y: y))
            g.addLine(to: CGPoint(x: column.x + column.width, y: y))
            g.strokePath()
        }
    }

    private static func sectionItem(_ title: String, style: ResumeStyle, column: Column,
                                    decoration: SectionDecoration) -> LaidOutItem {
        var textInset: CGFloat = 0
        var verticalPad: CGFloat = 0
        switch decoration {
        case .bar:
            textInset = 12
        case .filledBar:
            textInset = 8
            verticalPad = 4
        default:
            break
        }

        let attr = Attr.section(title, style: style)
        let sideInsets: CGFloat = decoration == .filledBar ? textInset * 2 : textInset
        let textWidth = column.width - sideInsets
        let textH = textHeight(attr, width: textWidth)
        let ruleGap = style.gap(3)

        var extra: CGFloat = 0
        switch decoration {
        case .rule: extra = ruleGap + 0.75
        case .shortRule, .bar: extra = ruleGap + 1.5
        case .filledBar, .none: extra = 0
        }

        let barColor = style.barColor
        let ruleColor = style.ruleColor
        let tintFill = style.titleBarFill
        let shortRuleWidth: CGFloat = 36
        let total = textH + verticalPad * 2 + extra

        return LaidOutItem(spaceBefore: style.gap(12), height: total, keepWithNext: true) { y, ctx in
            let g = ctx.cgContext

            if decoration == .filledBar {
                g.setFillColor(tintFill.cgColor)
                g.fill(CGRect(x: column.x, y: y, width: column.width, height: textH + verticalPad * 2))
            }

            attr.draw(with: CGRect(x: column.x + textInset, y: y + verticalPad, width: textWidth, height: textH),
                      options: drawOptions, context: nil)

            switch decoration {
            case .rule:
                let ruleY = y + textH + ruleGap
                g.setStrokeColor(ruleColor.cgColor)
                g.setLineWidth(0.75)
                g.move(to: CGPoint(x: column.x, y: ruleY))
                g.addLine(to: CGPoint(x: column.x + column.width, y: ruleY))
                g.strokePath()

            case .shortRule:
                let ruleY = y + textH + ruleGap
                g.setStrokeColor(ruleColor.cgColor)
                g.setLineWidth(1.5)
                g.move(to: CGPoint(x: column.x, y: ruleY))
                g.addLine(to: CGPoint(x: column.x + shortRuleWidth, y: ruleY))
                g.strokePath()

            case .bar:
                g.setFillColor(barColor.cgColor)
                g.fill(CGRect(x: column.x, y: y, width: 4, height: textH))
                let ruleY = y + textH + ruleGap
                g.setStrokeColor(barColor.withAlphaComponent(0.6).cgColor)
                g.setLineWidth(1.5)
                g.move(to: CGPoint(x: column.x + textInset, y: ruleY))
                g.addLine(to: CGPoint(x: column.x + textInset + shortRuleWidth, y: ruleY))
                g.strokePath()

            case .filledBar, .none:
                break
            }
        }
    }

    /// Line 1: title (left) and dates (right). Line 2: subtitle (left) and location (right).
    private static func entryItem(title: String, subtitle: String?, dates: String?, location: String?,
                                  style: ResumeStyle, column: Column, keepWithNext: Bool, timeline: Bool) -> LaidOutItem? {
        let (line1, line2): (String, String?) = title.isEmpty ? (subtitle ?? "", nil) : (title, subtitle)
        guard !line1.isEmpty || dates != nil || location != nil else { return nil }

        let inset: CGFloat = timeline ? timelineInset : 0
        let x = column.x + inset
        let width = column.width - inset
        let columnGap: CGFloat = 12

        let datesAttr = dates.map { Attr.entryDates($0, style: style) }
        let datesW = datesAttr.map { ceil($0.size().width) } ?? 0
        let titleW = max(40, width - (datesW > 0 ? datesW + columnGap : 0))
        let titleAttr = Attr.entryTitle(line1, style: style)
        let titleH = line1.isEmpty ? 0 : textHeight(titleAttr, width: titleW)
        let datesH = datesAttr.map { ceil($0.size().height) } ?? 0
        let line1H = max(titleH, datesH)

        let locAttr = location.map { Attr.entryLocation($0, style: style) }
        let locW = locAttr.map { ceil($0.size().width) } ?? 0
        let subAttr = line2.map { Attr.entrySubtitle($0, style: style) }
        let subW = max(40, width - (locW > 0 ? locW + columnGap : 0))
        let subH = subAttr.map { textHeight($0, width: subW) } ?? 0
        let locH = locAttr.map { ceil($0.size().height) } ?? 0
        let line2H = max(subH, locH)

        let lineGap = style.gap(1)
        let height = line1H + (line2H > 0 ? lineGap + line2H : 0)
        let tail = keepWithNext ? style.gap(1.5) : style.gap(6)
        let dotColor = style.barColor

        return LaidOutItem(spaceBefore: style.gap(6), height: height, keepWithNext: keepWithNext) { y, ctx in
            if timeline {
                let dotY = y + max(line1H, 12) / 2
                drawTimelineLine(ctx, x: column.x + timelineLineX, from: dotY, to: y + height + tail)
                drawTimelineDot(ctx, x: column.x + timelineLineX, y: dotY, color: dotColor)
            }

            if !line1.isEmpty {
                titleAttr.draw(with: CGRect(x: x, y: y, width: titleW, height: titleH), options: drawOptions, context: nil)
            }
            datesAttr?.draw(at: CGPoint(x: x + width - datesW, y: y))

            let y2 = y + line1H + lineGap
            subAttr?.draw(with: CGRect(x: x, y: y2, width: subW, height: subH), options: drawOptions, context: nil)
            locAttr?.draw(at: CGPoint(x: x + width - locW, y: y2))
        }
    }

    private static func bulletItem(_ text: String, style: ResumeStyle, column: Column, timeline: Bool) -> LaidOutItem {
        let inset: CGFloat = timeline ? timelineInset : 0
        let x = column.x + inset
        let textWidth = column.width - inset - ResumeStyle.bulletTextOffset
        let attr = Attr.bulletText(text, style: style)
        let glyph = Attr.bulletGlyph(style: style)
        let h = textHeight(attr, width: textWidth)
        let before = style.gap(1.5)

        return LaidOutItem(spaceBefore: before, height: h, keepWithNext: false) { y, ctx in
            if timeline {
                drawTimelineLine(ctx, x: column.x + timelineLineX, from: y - before, to: y + h)
            }
            glyph.draw(at: CGPoint(x: x + ResumeStyle.bulletIndent, y: y))
            attr.draw(with: CGRect(x: x + ResumeStyle.bulletTextOffset, y: y, width: textWidth, height: h),
                      options: drawOptions, context: nil)
        }
    }

    // MARK: - Timeline

    private static func drawTimelineLine(_ ctx: UIGraphicsPDFRendererContext, x: CGFloat, from: CGFloat, to: CGFloat) {
        let g = ctx.cgContext
        g.setStrokeColor(UIColor(white: 0.78, alpha: 1).cgColor)
        g.setLineWidth(1)
        g.move(to: CGPoint(x: x, y: from))
        g.addLine(to: CGPoint(x: x, y: to))
        g.strokePath()
    }

    private static func drawTimelineDot(_ ctx: UIGraphicsPDFRendererContext, x: CGFloat, y: CGFloat, color: UIColor) {
        let g = ctx.cgContext
        g.setFillColor(UIColor(white: 0.85, alpha: 1).cgColor)
        g.fillEllipse(in: CGRect(x: x - 6, y: y - 6, width: 12, height: 12))
        g.setFillColor(color.cgColor)
        g.fillEllipse(in: CGRect(x: x - 3.5, y: y - 3.5, width: 7, height: 7))
    }

    // MARK: - Inline rows (contact, links)

    /// A row of "•"-separated tokens that wraps onto new lines. Tokens with a URL become clickable links.
    private static func inlineRow(_ tokens: [Token], style: ResumeStyle, column: Column, centered: Bool,
                                  before: CGFloat, plainColor: UIColor) -> LaidOutItem? {
        guard !tokens.isEmpty else { return nil }

        let pageHeight = style.pageHeight
        let separator = Attr.inline("  •  ", style: style, color: style.muted)
        let sepW = ceil(separator.size().width)
        let lineH = ceil(style.font(style.smallSize).lineHeight)

        var attrs: [NSAttributedString] = []
        for token in tokens {
            let isLink = token.url != nil
            let color = isLink ? style.linkColor : plainColor
            attrs.append(Attr.inline(token.text, style: style, color: color, underline: isLink && style.underlineLinks))
        }
        let widths = attrs.map { ceil($0.size().width) }

        // Greedy line packing.
        var lines: [[Int]] = [[]]
        var used: CGFloat = 0
        for i in tokens.indices {
            let currentIsEmpty = lines[lines.count - 1].isEmpty
            let needed = (currentIsEmpty ? 0 : sepW) + widths[i]
            if used + needed > column.width, !currentIsEmpty {
                lines.append([i])
                used = widths[i]
            } else {
                lines[lines.count - 1].append(i)
                used += needed
            }
        }

        let packedLines = lines
        let height = CGFloat(packedLines.count) * lineH

        return LaidOutItem(spaceBefore: before, height: height, keepWithNext: false) { y, ctx in
            for (lineIndex, line) in packedLines.enumerated() {
                var lineWidth: CGFloat = 0
                for (n, idx) in line.enumerated() { lineWidth += widths[idx] + (n > 0 ? sepW : 0) }

                var cursor = column.x + (centered ? (column.width - lineWidth) / 2 : 0)
                let lineY = y + CGFloat(lineIndex) * lineH

                for (n, idx) in line.enumerated() {
                    if n > 0 {
                        separator.draw(at: CGPoint(x: cursor, y: lineY))
                        cursor += sepW
                    }
                    attrs[idx].draw(at: CGPoint(x: cursor, y: lineY))
                    if let url = tokens[idx].url {
                        // setURL expects PDF user space (origin bottom-left), so flip y.
                        let rect = CGRect(x: cursor, y: pageHeight - lineY - lineH, width: widths[idx], height: lineH)
                        ctx.setURL(url, for: rect)
                    }
                    cursor += widths[idx]
                }
            }
        }
    }

    // MARK: - Left column

    private static func sidebarPhotoItem(_ data: Data, column: Column) -> LaidOutItem {
        let diameter = min(column.width * 0.78, 118)
        return LaidOutItem(spaceBefore: 0, height: diameter, keepWithNext: true) { y, ctx in
            guard let image = UIImage(data: data) else { return }
            let center = CGPoint(x: column.x + column.width / 2, y: y + diameter / 2)
            drawCircularPhoto(image, center: center, diameter: diameter, ring: UIColor(white: 1, alpha: 0.9), ctx: ctx)
        }
    }

    private static func contactItems(_ doc: ResumeDocument, style: ResumeStyle, column: Column,
                                     decoration: SectionDecoration) -> [LaidOutItem] {
        let mailURL = doc.email.flatMap { URL(string: "mailto:\($0)") }
        var lines: [Token] = doc.contactParts.map { Token(text: $0, url: $0 == doc.email ? mailURL : nil) }
        lines.append(contentsOf: doc.links.map { Token(text: $0.label, url: $0.url) })
        guard !lines.isEmpty else { return [] }

        var items: [LaidOutItem] = []
        items.append(sectionItem("Contact", style: style, column: column, decoration: decoration))
        for line in lines {
            items.append(linkLineItem(line, style: style, column: column))
        }
        return items
    }

    private static func linkLineItem(_ token: Token, style: ResumeStyle, column: Column) -> LaidOutItem {
        let isLink = token.url != nil
        let color = isLink ? style.linkColor : style.ink
        let attr = Attr.inline(token.text, style: style, color: color, underline: isLink && style.underlineLinks)
        let h = textHeight(attr, width: column.width)
        let pageHeight = style.pageHeight

        return LaidOutItem(spaceBefore: style.gap(5), height: h, keepWithNext: false) { y, ctx in
            attr.draw(with: CGRect(x: column.x, y: y, width: column.width, height: h), options: drawOptions, context: nil)
            if let url = token.url {
                let rect = CGRect(x: column.x, y: pageHeight - y - h, width: column.width, height: h)
                ctx.setURL(url, for: rect)
            }
        }
    }

    private static func sidebarBlockItems(_ blocks: [ResumeDocument.Block], style: ResumeStyle, column: Column,
                                          filled: Bool, pills: Bool, decoration: SectionDecoration) -> [LaidOutItem] {
        let leftStyle = filled ? style.onSidebar() : style
        let paper = style.onPaper()
        var items: [LaidOutItem] = []

        for block in blocks {
            items.append(sectionItem(block.title, style: leftStyle, column: column, decoration: decoration))

            let nodes = block.nodes
            var i = 0
            while i < nodes.count {
                switch nodes[i] {
                case .entry(let title, let subtitle, let dates, let location):
                    var bullets: [String] = []
                    var j = i + 1
                    while j < nodes.count, case .bullet(let text) = nodes[j] {
                        bullets.append(text)
                        j += 1
                    }
                    if block.kind == .skills && pills {
                        items.append(pillItem(title: title, lines: bullets, style: paper, column: column))
                    } else {
                        items.append(stackedEntryItem(title: title, subtitle: subtitle, dates: dates,
                                                      location: location, bullets: bullets, style: leftStyle, column: column))
                    }
                    i = j

                case .paragraph(let text):
                    items.append(textItem(Attr.body(text, style: leftStyle), column: column, before: style.gap(4), keep: false))
                    i += 1

                default:
                    i += 1
                }
            }
        }
        return items
    }

    /// A rounded card, used for skill groups in the Sidebar template.
    private static func pillItem(title: String, lines: [String], style: ResumeStyle, column: Column) -> LaidOutItem {
        let padX: CGFloat = 10
        let padY: CGFloat = 8
        let innerWidth = column.width - padX * 2

        let titleAttr = Attr.entryTitle(title, style: style)
        let titleH = title.isEmpty ? 0 : textHeight(titleAttr, width: innerWidth)
        let lineAttrs = lines.map { Attr.body($0, style: style) }
        let lineHeights = lineAttrs.map { textHeight($0, width: innerWidth) }
        var linesH: CGFloat = 0
        for h in lineHeights { linesH += h }

        let titleGap: CGFloat = (titleH > 0 && !lines.isEmpty) ? style.gap(2) : 0
        let total = padY * 2 + titleH + titleGap + linesH
        let fill = style.pillFill

        return LaidOutItem(spaceBefore: style.gap(8), height: total, keepWithNext: false) { y, ctx in
            let g = ctx.cgContext
            let card = CGRect(x: column.x, y: y, width: column.width, height: total)
            g.setFillColor(fill.cgColor)
            g.addPath(UIBezierPath(roundedRect: card, cornerRadius: 10).cgPath)
            g.fillPath()

            var cursor = y + padY
            if titleH > 0 {
                titleAttr.draw(with: CGRect(x: column.x + padX, y: cursor, width: innerWidth, height: titleH),
                               options: drawOptions, context: nil)
                cursor += titleH + titleGap
            }
            for (index, attr) in lineAttrs.enumerated() {
                let h = lineHeights[index]
                attr.draw(with: CGRect(x: column.x + padX, y: cursor, width: innerWidth, height: h),
                          options: drawOptions, context: nil)
                cursor += h
            }
        }
    }

    /// Stacked lines (title, subtitle, dates and location, details) for narrow columns.
    private static func stackedEntryItem(title: String, subtitle: String?, dates: String?, location: String?,
                                         bullets: [String], style: ResumeStyle, column: Column) -> LaidOutItem {
        var parts: [LaidOutItem] = []

        if !title.isEmpty {
            parts.append(textItem(Attr.entryTitle(title, style: style), column: column, before: 0, keep: true))
        }
        if let subtitle {
            parts.append(textItem(Attr.body(subtitle, style: style), column: column, before: style.gap(1), keep: true))
        }
        let meta = [dates, location].compactMap { $0 }.joined(separator: "  •  ")
        if !meta.isEmpty {
            parts.append(textItem(Attr.inline(meta, style: style, color: style.muted), column: column, before: style.gap(1), keep: false))
        }
        for bullet in bullets {
            parts.append(textItem(Attr.inline(bullet, style: style, color: style.ink), column: column, before: style.gap(2), keep: false))
        }

        return composite(parts, topPad: 0, bottomPad: 0, spaceBefore: style.gap(8), keepWithNext: false, bleeds: false, background: nil)
    }

    // MARK: - Pagination

    /// Flows items onto pages. Headings and entries stay with what follows them.
    /// `firstTop` is where page 1 starts (below a full-width header); later pages start at `top`.
    private static func paginate(_ items: [LaidOutItem], firstTop: CGFloat, top: CGFloat, bottom: CGFloat) -> [[Placement]] {
        var pages: [[Placement]] = [[]]
        var y = firstTop

        for i in items.indices {
            let item = items[i]

            if item.bleedsToTop, i == 0 {
                pages[0].append(Placement(item: item, y: 0))
                y = item.height
                continue
            }

            // Height of this item plus up to two "keep with next" followers.
            var needed = item.height
            var j = i
            var chain = 0
            while items[j].keepWithNext, j + 1 < items.count, chain < 2 {
                j += 1
                chain += 1
                needed += items[j].spaceBefore + items[j].height
            }

            let pageIsEmpty = pages[pages.count - 1].isEmpty
            var before = pageIsEmpty ? 0 : item.spaceBefore
            if !pageIsEmpty, y + before + needed > bottom {
                pages.append([])
                y = top
                before = 0
            }

            y += before
            pages[pages.count - 1].append(Placement(item: item, y: y))
            y += item.height
        }
        return pages
    }

    // MARK: - Free-form (canvas blocks)

    private static func makeFreeformPDF(_ resume: Resume, style: ResumeStyle) -> Data {
        let pageSize = style.pageFormat.size
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))

        // UIKit drawing already uses a top-left origin inside a PDF renderer, so block frames
        // (stored top-left) draw directly. No manual flipping.
        return renderer.pdfData { ctx in
            ctx.beginPage()
            // Block frames are stored in page points, the same space the canvas edits in.
            for block in resume.blocks.sorted(by: { $0.z < $1.z }) {
                FreeformText.draw(block)
            }
        }
    }
}
