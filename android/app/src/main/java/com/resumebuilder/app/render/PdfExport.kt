package com.resumebuilder.app.render

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.pdf.PdfDocument
import com.resumebuilder.app.data.Block
import com.resumebuilder.app.data.BlockKind
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.render.ResumeDocument.Node
import java.io.ByteArrayOutputStream
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/**
 * The one renderer. Export, the live preview and thumbnails all draw through [layout], so a template
 * only has to be built here. This is a port of the iPhone layout engine: items are measured first,
 * then flowed onto pages.
 *
 * Android's PdfDocument cannot add link annotations, so links are drawn (and underlined where the
 * iPhone version underlines them) but are not tappable in the exported file.
 */
object PdfExport {
    private const val timelineInset = 18f
    private const val timelineLineX = 5f

    // MARK: Types

    private class Column(val x: Float, val width: Float)

    /** One measured, drawable unit (a heading, an entry, a bullet...). */
    private class Item(
        val spaceBefore: Float,
        val height: Float,
        /** Never left alone at the bottom of a page without the item after it. */
        val keepWithNext: Boolean,
        /** Placed at the very top edge of the first page (full-width header bands). */
        val bleedsToTop: Boolean = false,
        val draw: (y: Float, c: Canvas) -> Unit
    )

    private class Placement(val item: Item, val y: Float)

    class PageLayout internal constructor(val pageCount: Int, private val drawer: (Int, Canvas) -> Unit) {
        fun drawPage(index: Int, canvas: Canvas) = drawer(index, canvas)
    }

    private class Token(val text: String, val url: String?)

    // MARK: Entry points

    /** PDF bytes for a resume, using its own paper size unless [pageFormat] overrides it. */
    fun makePdf(resume: Resume, pageFormat: PageFormat? = null): ByteArray {
        var style = ResumeStyle.from(resume.theme)
        if (pageFormat != null) style = style.copy(pageFormat = pageFormat)
        return if (resume.isFreeform) makeFreeformPdf(resume, style)
        else makeData(ResumeDocument(resume), style)
    }

    fun makeData(doc: ResumeDocument, style: ResumeStyle): ByteArray {
        val layout = layout(doc, style)
        val pdf = PdfDocument()
        for (i in 0 until layout.pageCount) {
            val info = PdfDocument.PageInfo.Builder(style.pageWidth.toInt(), style.pageHeight.toInt(), i + 1).create()
            val page = pdf.startPage(info)
            layout.drawPage(i, page.canvas)
            pdf.finishPage(page)
        }
        return finish(pdf)
    }

    private fun makeFreeformPdf(resume: Resume, style: ResumeStyle): ByteArray {
        val pdf = PdfDocument()
        val info = PdfDocument.PageInfo.Builder(style.pageWidth.toInt(), style.pageHeight.toInt(), 1).create()
        val page = pdf.startPage(info)
        drawFreeform(resume.blocks, page.canvas)
        pdf.finishPage(page)
        return finish(pdf)
    }

    private fun finish(pdf: PdfDocument): ByteArray {
        val out = ByteArrayOutputStream()
        pdf.writeTo(out)
        pdf.close()
        return out.toByteArray()
    }

    fun drawFreeform(blocks: List<Block>, canvas: Canvas) {
        canvas.drawColor(Color.WHITE)
        for (b in blocks.sortedBy { it.z }) FreeformText.draw(b, canvas)
    }

    /** Measures the document and returns something that can draw any page onto any canvas. */
    fun layout(doc: ResumeDocument, style: ResumeStyle): PageLayout =
        if (style.template.isTwoColumn) twoColumnLayout(doc, style) else singleColumnLayout(doc, style)

    /** Page [index] as a bitmap [widthPx] wide. White paper. */
    fun renderBitmap(layout: PageLayout, style: ResumeStyle, index: Int, widthPx: Int): Bitmap {
        val scale = widthPx / style.pageWidth
        val bmp = Bitmap.createBitmap(widthPx, (style.pageHeight * scale).toInt(), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.drawColor(Color.WHITE)
        c.scale(scale, scale)
        layout.drawPage(index, c)
        return bmp
    }

    fun renderFreeformBitmap(blocks: List<Block>, style: ResumeStyle, widthPx: Int): Bitmap {
        val scale = widthPx / style.pageWidth
        val bmp = Bitmap.createBitmap(widthPx, (style.pageHeight * scale).toInt(), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.scale(scale, scale)
        drawFreeform(blocks, c)
        return bmp
    }

    // MARK: Page layouts

    private fun singleColumnLayout(doc: ResumeDocument, style: ResumeStyle): PageLayout {
        val column = Column(style.margin, style.contentWidth)
        val items = mutableListOf<Item>()
        items += singleColumnHeader(doc, style, column)
        if (style.template.headerRule) items += ruleItem(column, Colors.gray(0.45f), style.gap(8f))
        items += bodyItems(doc.blocks(style.template), style, column, style.template.sectionDecoration, style.template.usesTimeline)

        val pages = paginate(items, style.margin, style.margin, style.pageHeight - style.margin)
        return PageLayout(pages.size) { index, c ->
            for (p in pages[index]) p.item.draw(p.y, c)
            drawFooter(c, index, pages.size, doc.name, style, style.pageWidth / 2)
        }
    }

    /** Sidebar, Ribbon, Profile and Elegant: a left column for contact, skills and education, and a right column for the rest. */
    private fun twoColumnLayout(doc: ResumeDocument, style: ResumeStyle): PageLayout {
        val template = style.template
        val sideWidth = style.sidebarWidth
        val pad = style.columnPadding
        val filled = template.sidebarFilled
        val top = style.margin * 0.8f
        val bottom = style.pageHeight - style.margin
        val pageW = style.pageWidth

        val leftColumn: Column
        val rightColumn: Column
        if (filled) {
            leftColumn = Column(pad, sideWidth - pad * 2)
            rightColumn = Column(sideWidth + pad, pageW - sideWidth - pad * 2)
        } else {
            leftColumn = Column(style.margin, sideWidth - style.margin - pad * 0.5f)
            rightColumn = Column(sideWidth + pad, pageW - sideWidth - pad - style.margin)
        }

        val leftStyle = if (filled) style.onSidebar() else style
        val leftDecoration = if (filled) SectionDecoration.ShortRule else SectionDecoration.Rule

        var fullHeader: Item? = null
        var fullHeaderY = 0f
        var firstTop = top
        val rightItems = mutableListOf<Item>()

        if (template.headerInColumn) {
            if (template == ResumeTemplate.Sidebar) {
                rightItems += sidebarHeaderBand(doc, style, rightColumn, sideWidth, top)
            } else {
                val parts = headerParts(doc, style, rightColumn, centered = false, includeContact = false)
                rightItems += composite(parts, 0f, 0f, keepWithNext = true, bleeds = false)
            }
        } else {
            val (item, y) = fullWidthHeader(doc, style)
            fullHeader = item
            fullHeaderY = y
            firstTop = y + item.height + style.gap(14f)
        }

        val leftItems = mutableListOf<Item>()
        if (filled && template.supportsPhoto && doc.photo != null) leftItems += sidebarPhotoItem(doc.photo, leftColumn)
        leftItems += contactItems(doc, leftStyle, leftColumn, leftDecoration)
        leftItems += sidebarBlockItems(doc.blocks.filter { it.kind.isSidebarKind }, style, leftColumn,
            filled, template.usesSkillPills, leftDecoration)

        rightItems += bodyItems(doc.blocks.filter { !it.kind.isSidebarKind }, style, rightColumn,
            template.sectionDecoration, template == ResumeTemplate.Sidebar)

        val leftPages = paginate(leftItems, firstTop, top, bottom)
        val rightPages = paginate(rightItems, firstTop, top, bottom)
        val count = max(leftPages.size, rightPages.size)
        val footerCenter = sideWidth + (pageW - sideWidth) / 2
        val dividerFirstTop = firstTop - style.gap(6f)
        val fillColors = style.fillColors
        val hasDivider = template == ResumeTemplate.Elegant
        val dividerX = sideWidth + pad * 0.25f

        return PageLayout(count) { index, c ->
            if (filled) fillBackground(c, RectF(0f, 0f, sideWidth, style.pageHeight), fillColors)
            if (index == 0 && fullHeader != null) fullHeader.draw(fullHeaderY, c)
            if (hasDivider) {
                val p = strokePaint(Colors.gray(0.75f), 0.75f)
                c.drawLine(dividerX, if (index == 0) dividerFirstTop else top, dividerX, bottom, p)
            }
            if (index < leftPages.size) for (p in leftPages[index]) p.item.draw(p.y, c)
            if (index < rightPages.size) for (p in rightPages[index]) p.item.draw(p.y, c)
            drawFooter(c, index, count, doc.name, style, footerCenter)
        }
    }

    private fun drawFooter(c: Canvas, index: Int, count: Int, name: String, style: ResumeStyle, centerX: Float) {
        if (count <= 1) return
        val footer = Attr.inline("$name · Page ${index + 1} of $count", style.onPaper(), ResumeStyle.paperMuted)
        footer.drawAt(c, centerX - footer.naturalWidth / 2, style.pageHeight - style.margin / 2 - footer.lineHeight / 2)
    }

    // MARK: Drawing helpers

    private fun strokePaint(color: Int, width: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        this.color = color; strokeWidth = width; style = Paint.Style.STROKE
    }

    private fun fillPaint(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color; style = Paint.Style.FILL }

    /** Fills a rectangle with a diagonal gradient. Two equal colors make a solid fill. */
    private fun fillBackground(c: Canvas, rect: RectF, colors: IntArray) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        if (colors.size >= 2 && colors[0] != colors[1]) {
            p.shader = LinearGradient(rect.left, rect.top, rect.right, rect.bottom, colors[0], colors[1], Shader.TileMode.CLAMP)
        } else {
            p.color = colors.first()
        }
        c.drawRect(rect, p)
    }

    /** A photo cropped to a circle, filling it without distortion, with a thin ring. */
    private fun drawCircularPhoto(c: Canvas, bmp: Bitmap, cx: Float, cy: Float, diameter: Float, ring: Int) {
        val rect = RectF(cx - diameter / 2, cy - diameter / 2, cx + diameter / 2, cy + diameter / 2)
        c.save()
        val clip = Path().apply { addOval(rect, Path.Direction.CW) }
        c.clipPath(clip)
        val scale = max(diameter / bmp.width, diameter / bmp.height)
        val w = bmp.width * scale
        val h = bmp.height * scale
        val dst = RectF(rect.centerX() - w / 2, rect.centerY() - h / 2, rect.centerX() + w / 2, rect.centerY() + h / 2)
        c.drawBitmap(bmp, null, dst, Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG))
        c.restore()
        c.drawOval(RectF(rect.left + 1.25f, rect.top + 1.25f, rect.right - 1.25f, rect.bottom - 1.25f), strokePaint(ring, 2.5f))
    }

    private fun decode(data: ByteArray): Bitmap? = BitmapFactory.decodeByteArray(data, 0, data.size)

    // MARK: Headers

    private fun headerParts(doc: ResumeDocument, style: ResumeStyle, column: Column, centered: Boolean, includeContact: Boolean): List<Item> {
        val parts = mutableListOf<Item>()
        parts += textItem(Attr.name(doc.name, style, centered), column, 0f, true)
        if (doc.headline.isNotEmpty()) {
            parts += textItem(Attr.headline(doc.headline, style, centered), column,
                style.gap(if (style.template.uppercaseHeadline) 6f else 2f), true)
        }
        if (includeContact) {
            val contact = doc.contactParts.map { Token(it, if (it == doc.email) "mailto:$it" else null) }
            inlineRow(contact, style, column, centered, style.gap(4f), style.contactColor)?.let { parts += it }
            val links = doc.links.map { Token(it.label, it.url) }
            inlineRow(links, style, column, centered, style.gap(2f), style.contactColor)?.let { parts += it }
        }
        return parts
    }

    private fun singleColumnHeader(doc: ResumeDocument, style: ResumeStyle, column: Column): Item {
        val centered = style.template.centeredHeader
        val parts = headerParts(doc, style, column, centered, includeContact = true)
        if (!style.template.headerBand) return composite(parts, 0f, 0f, keepWithNext = true, bleeds = false)
        val pageW = style.pageWidth
        val colors = style.bandColors
        return composite(parts, style.margin * 0.6f, style.gap(10f), keepWithNext = true, bleeds = true) { y, h, c ->
            fillBackground(c, RectF(0f, y, pageW, y + h), colors)
        }
    }

    /** Sidebar template: a tinted band above the right column. */
    private fun sidebarHeaderBand(doc: ResumeDocument, style: ResumeStyle, column: Column, sideWidth: Float, top: Float): Item {
        val parts = headerParts(doc, style, column, centered = true, includeContact = false)
        val pageW = style.pageWidth
        val colors = style.bandColors
        return composite(parts, top, style.gap(12f), keepWithNext = true, bleeds = true) { y, h, c ->
            fillBackground(c, RectF(sideWidth, y, pageW, y + h), colors)
        }
    }

    private fun fullWidthHeader(doc: ResumeDocument, style: ResumeStyle): Pair<Item, Float> =
        if (style.template == ResumeTemplate.Profile) profileHeader(doc, style) to 0f
        else elegantHeader(doc, style) to style.margin

    /** Elegant: wide-spaced centered name, small caps headline, thin rule. */
    private fun elegantHeader(doc: ResumeDocument, style: ResumeStyle): Item {
        val column = Column(style.margin, style.contentWidth)
        val parts = headerParts(doc, style, column, centered = true, includeContact = false).toMutableList()
        parts += ruleItem(column, Colors.gray(0.3f), style.gap(10f))
        return composite(parts, 0f, 0f, keepWithNext = true, bleeds = false)
    }

    /** Profile: a full-width gradient header with a round photo beside the name. */
    private fun profileHeader(doc: ResumeDocument, style: ResumeStyle): Item {
        val pageW = style.pageWidth
        val topPad = style.margin * 0.7f
        val bottomPad = style.margin * 0.5f
        val photoSize = if (doc.photo == null) 0f else 84f
        val textX = style.margin + if (photoSize > 0) photoSize + 20 else 0f
        val textColumn = Column(textX, pageW - textX - style.margin)
        val light = style.onSidebar()

        val parts = mutableListOf<Item>()
        parts += textItem(Attr.name(doc.name, light, false), textColumn, 0f, true)
        if (doc.headline.isNotEmpty()) parts += textItem(Attr.headline(doc.headline, light, false), textColumn, style.gap(2f), true)
        val stack = composite(parts, 0f, 0f, keepWithNext = true, bleeds = false)

        val contentHeight = max(photoSize, stack.height)
        val total = topPad + contentHeight + bottomPad
        val colors = style.fillColors
        val photo = doc.photo
        val margin = style.margin

        return Item(0f, total, true, bleedsToTop = true) { y, c ->
            fillBackground(c, RectF(0f, y, pageW, y + total), colors)
            if (photoSize > 0 && photo != null) {
                decode(photo)?.let {
                    drawCircularPhoto(c, it, margin + photoSize / 2, y + topPad + contentHeight / 2, photoSize, Color.WHITE)
                }
            }
            stack.draw(y + topPad + (contentHeight - stack.height) / 2, c)
        }
    }

    /** Stacks several items into one, optionally with a background drawn first. */
    private fun composite(
        parts: List<Item>, topPad: Float, bottomPad: Float, spaceBefore: Float = 0f,
        keepWithNext: Boolean, bleeds: Boolean, background: ((y: Float, h: Float, c: Canvas) -> Unit)? = null
    ): Item {
        val offsets = ArrayList<Float>()
        var cursor = topPad
        parts.forEachIndexed { i, part ->
            if (i > 0) cursor += part.spaceBefore
            offsets += cursor
            cursor += part.height
        }
        val total = cursor + bottomPad
        return Item(spaceBefore, total, keepWithNext, bleeds) { y, c ->
            background?.invoke(y, total, c)
            parts.forEachIndexed { i, part -> part.draw(y + offsets[i], c) }
        }
    }

    // MARK: Body

    private fun bodyItems(blocks: List<ResumeDocument.Block>, style: ResumeStyle, column: Column,
                          decoration: SectionDecoration, timeline: Boolean): List<Item> {
        val items = mutableListOf<Item>()
        for (block in blocks) {
            items += sectionItem(block.title, style, column, decoration)
            val useTimeline = timeline && block.kind == com.resumebuilder.app.data.SectionKind.Experience
            block.nodes.forEachIndexed { index, node ->
                when (node) {
                    is Node.Entry -> {
                        val nextIsBullet = block.nodes.getOrNull(index + 1) is Node.Bullet
                        entryItem(node.title, node.subtitle, node.dates, node.location, style, column, nextIsBullet, useTimeline)
                            ?.let { items += it }
                    }
                    is Node.Paragraph -> items += textItem(Attr.body(node.text, style), column, style.gap(2f), false)
                    is Node.Bullet -> items += bulletItem(node.text, style, column, useTimeline)
                }
            }
        }
        return items
    }

    private fun textItem(t: Txt, column: Column, before: Float, keep: Boolean): Item {
        val h = t.height(column.width)
        return Item(before, h, keep) { y, c -> t.draw(c, column.x, y, column.width) }
    }

    private fun ruleItem(column: Column, color: Int, before: Float): Item {
        val thickness = 0.75f
        return Item(before, thickness, false) { y, c ->
            c.drawLine(column.x, y, column.x + column.width, y, strokePaint(color, thickness))
        }
    }

    private fun sectionItem(title: String, style: ResumeStyle, column: Column, decoration: SectionDecoration): Item {
        var textInset = 0f
        var verticalPad = 0f
        when (decoration) {
            SectionDecoration.Bar -> textInset = 12f
            SectionDecoration.FilledBar -> { textInset = 8f; verticalPad = 4f }
            else -> {}
        }
        val attr = Attr.section(title, style)
        val sideInsets = if (decoration == SectionDecoration.FilledBar) textInset * 2 else textInset
        val textWidth = column.width - sideInsets
        val textH = attr.height(textWidth)
        val ruleGap = style.gap(3f)
        val extra = when (decoration) {
            SectionDecoration.Rule -> ruleGap + 0.75f
            SectionDecoration.ShortRule, SectionDecoration.Bar -> ruleGap + 1.5f
            else -> 0f
        }
        val barColor = style.barColor
        val ruleColor = style.ruleColor
        val tintFill = style.titleBarFill
        val shortRuleWidth = 36f
        val total = textH + verticalPad * 2 + extra

        return Item(style.gap(12f), total, true) { y, c ->
            if (decoration == SectionDecoration.FilledBar) {
                c.drawRect(column.x, y, column.x + column.width, y + textH + verticalPad * 2, fillPaint(tintFill))
            }
            attr.draw(c, column.x + textInset, y + verticalPad, textWidth)
            when (decoration) {
                SectionDecoration.Rule -> {
                    val ry = y + textH + ruleGap
                    c.drawLine(column.x, ry, column.x + column.width, ry, strokePaint(ruleColor, 0.75f))
                }
                SectionDecoration.ShortRule -> {
                    val ry = y + textH + ruleGap
                    c.drawLine(column.x, ry, column.x + shortRuleWidth, ry, strokePaint(ruleColor, 1.5f))
                }
                SectionDecoration.Bar -> {
                    c.drawRect(column.x, y, column.x + 4, y + textH, fillPaint(barColor))
                    val ry = y + textH + ruleGap
                    c.drawLine(column.x + textInset, ry, column.x + textInset + shortRuleWidth, ry,
                        strokePaint(Colors.withAlpha(barColor, 0.6f), 1.5f))
                }
                else -> {}
            }
        }
    }

    /** Line 1: title (left) and dates (right). Line 2: subtitle (left) and location (right). */
    private fun entryItem(title: String, subtitle: String?, dates: String?, location: String?, style: ResumeStyle,
                          column: Column, keepWithNext: Boolean, timeline: Boolean): Item? {
        val line1 = if (title.isEmpty()) (subtitle ?: "") else title
        val line2 = if (title.isEmpty()) null else subtitle
        if (line1.isEmpty() && dates == null && location == null) return null

        val inset = if (timeline) timelineInset else 0f
        val x = column.x + inset
        val width = column.width - inset
        val columnGap = 12f

        val datesAttr = dates?.let { Attr.entryDates(it, style) }
        val datesW = datesAttr?.naturalWidth ?: 0f
        val titleW = max(40f, width - if (datesW > 0) datesW + columnGap else 0f)
        val titleAttr = Attr.entryTitle(line1, style)
        val titleH = if (line1.isEmpty()) 0f else titleAttr.height(titleW)
        val datesH = datesAttr?.lineHeight ?: 0f
        val line1H = max(titleH, datesH)

        val locAttr = location?.let { Attr.entryLocation(it, style) }
        val locW = locAttr?.naturalWidth ?: 0f
        val subAttr = line2?.let { Attr.entrySubtitle(it, style) }
        val subW = max(40f, width - if (locW > 0) locW + columnGap else 0f)
        val subH = subAttr?.height(subW) ?: 0f
        val locH = locAttr?.lineHeight ?: 0f
        val line2H = max(subH, locH)

        val lineGap = style.gap(1f)
        val height = line1H + if (line2H > 0) lineGap + line2H else 0f
        val tail = if (keepWithNext) style.gap(1.5f) else style.gap(6f)
        val dotColor = style.barColor

        return Item(style.gap(6f), height, keepWithNext) { y, c ->
            if (timeline) {
                val dotY = y + max(line1H, 12f) / 2
                drawTimelineLine(c, column.x + timelineLineX, dotY, y + height + tail)
                drawTimelineDot(c, column.x + timelineLineX, dotY, dotColor)
            }
            if (line1.isNotEmpty()) titleAttr.draw(c, x, y, titleW)
            datesAttr?.drawAt(c, x + width - datesW, y)
            val y2 = y + line1H + lineGap
            subAttr?.draw(c, x, y2, subW)
            locAttr?.drawAt(c, x + width - locW, y2)
        }
    }

    private fun bulletItem(text: String, style: ResumeStyle, column: Column, timeline: Boolean): Item {
        val inset = if (timeline) timelineInset else 0f
        val x = column.x + inset
        val textWidth = column.width - inset - ResumeStyle.bulletTextOffset
        val attr = Attr.bulletText(text, style)
        val glyph = Attr.bulletGlyph(style)
        val h = attr.height(textWidth)
        val before = style.gap(1.5f)
        return Item(before, h, false) { y, c ->
            if (timeline) drawTimelineLine(c, column.x + timelineLineX, y - before, y + h)
            glyph.drawAt(c, x + ResumeStyle.bulletIndent, y)
            attr.draw(c, x + ResumeStyle.bulletTextOffset, y, textWidth)
        }
    }

    // MARK: Timeline

    private fun drawTimelineLine(c: Canvas, x: Float, from: Float, to: Float) {
        c.drawLine(x, from, x, to, strokePaint(Colors.gray(0.78f), 1f))
    }

    private fun drawTimelineDot(c: Canvas, x: Float, y: Float, color: Int) {
        c.drawOval(RectF(x - 6, y - 6, x + 6, y + 6), fillPaint(Colors.gray(0.85f)))
        c.drawOval(RectF(x - 3.5f, y - 3.5f, x + 3.5f, y + 3.5f), fillPaint(color))
    }

    // MARK: Inline rows (contact, links)

    /** A row of "•"-separated tokens that wraps onto new lines. */
    private fun inlineRow(tokens: List<Token>, style: ResumeStyle, column: Column, centered: Boolean,
                          before: Float, plainColor: Int): Item? {
        if (tokens.isEmpty()) return null
        val separator = Attr.inline("  •  ", style, style.muted)
        val sepW = separator.naturalWidth
        val lineH = Attr.inline("Ag", style, plainColor).lineHeight

        val attrs = tokens.map { t ->
            val isLink = t.url != null
            Attr.inline(t.text, style, if (isLink) style.linkColor else plainColor, isLink && style.underlineLinks)
        }
        val widths = attrs.map { it.naturalWidth }

        // Greedy line packing.
        val lines = mutableListOf(mutableListOf<Int>())
        var used = 0f
        for (i in tokens.indices) {
            val currentIsEmpty = lines.last().isEmpty()
            val needed = (if (currentIsEmpty) 0f else sepW) + widths[i]
            if (used + needed > column.width && !currentIsEmpty) {
                lines += mutableListOf(i)
                used = widths[i]
            } else {
                lines.last().add(i)
                used += needed
            }
        }
        val height = lines.size * lineH

        return Item(before, height, false) { y, c ->
            lines.forEachIndexed { lineIndex, line ->
                var lineWidth = 0f
                line.forEachIndexed { n, idx -> lineWidth += widths[idx] + if (n > 0) sepW else 0f }
                var cursor = column.x + if (centered) (column.width - lineWidth) / 2 else 0f
                val lineY = y + lineIndex * lineH
                line.forEachIndexed { n, idx ->
                    if (n > 0) { separator.drawAt(c, cursor, lineY); cursor += sepW }
                    attrs[idx].drawAt(c, cursor, lineY)
                    cursor += widths[idx]
                }
            }
        }
    }

    // MARK: Left column

    private fun sidebarPhotoItem(data: ByteArray, column: Column): Item {
        val diameter = min(column.width * 0.78f, 118f)
        return Item(0f, diameter, true) { y, c ->
            decode(data)?.let { drawCircularPhoto(c, it, column.x + column.width / 2, y + diameter / 2, diameter, Colors.white(1f, 0.9f)) }
        }
    }

    private fun contactItems(doc: ResumeDocument, style: ResumeStyle, column: Column, decoration: SectionDecoration): List<Item> {
        val lines = doc.contactParts.map { Token(it, if (it == doc.email) "mailto:$it" else null) } +
            doc.links.map { Token(it.label, it.url) }
        if (lines.isEmpty()) return emptyList()
        val items = mutableListOf<Item>()
        items += sectionItem("Contact", style, column, decoration)
        for (line in lines) items += linkLineItem(line, style, column)
        return items
    }

    private fun linkLineItem(token: Token, style: ResumeStyle, column: Column): Item {
        val isLink = token.url != null
        val attr = Attr.inline(token.text, style, if (isLink) style.linkColor else style.ink, isLink && style.underlineLinks)
        val h = attr.height(column.width)
        return Item(style.gap(5f), h, false) { y, c -> attr.draw(c, column.x, y, column.width) }
    }

    private fun sidebarBlockItems(blocks: List<ResumeDocument.Block>, style: ResumeStyle, column: Column,
                                  filled: Boolean, pills: Boolean, decoration: SectionDecoration): List<Item> {
        val leftStyle = if (filled) style.onSidebar() else style
        val paper = style.onPaper()
        val items = mutableListOf<Item>()
        for (block in blocks) {
            items += sectionItem(block.title, leftStyle, column, decoration)
            val nodes = block.nodes
            var i = 0
            while (i < nodes.size) {
                when (val n = nodes[i]) {
                    is Node.Entry -> {
                        val bullets = mutableListOf<String>()
                        var j = i + 1
                        while (j < nodes.size && nodes[j] is Node.Bullet) { bullets += (nodes[j] as Node.Bullet).text; j++ }
                        items += if (block.kind == com.resumebuilder.app.data.SectionKind.Skills && pills)
                            pillItem(n.title, bullets, paper, column)
                        else stackedEntryItem(n.title, n.subtitle, n.dates, n.location, bullets, leftStyle, column)
                        i = j
                    }
                    is Node.Paragraph -> { items += textItem(Attr.body(n.text, leftStyle), column, style.gap(4f), false); i++ }
                    else -> i++
                }
            }
        }
        return items
    }

    /** A rounded card, used for skill groups in the Sidebar template. */
    private fun pillItem(title: String, lines: List<String>, style: ResumeStyle, column: Column): Item {
        val padX = 10f
        val padY = 8f
        val innerWidth = column.width - padX * 2
        val titleAttr = Attr.entryTitle(title, style)
        val titleH = if (title.isEmpty()) 0f else titleAttr.height(innerWidth)
        val lineAttrs = lines.map { Attr.body(it, style) }
        val lineHeights = lineAttrs.map { it.height(innerWidth) }
        val linesH = lineHeights.sum()
        val titleGap = if (titleH > 0 && lines.isNotEmpty()) style.gap(2f) else 0f
        val total = padY * 2 + titleH + titleGap + linesH
        val fill = style.pillFill

        return Item(style.gap(8f), total, false) { y, c ->
            c.drawRoundRect(RectF(column.x, y, column.x + column.width, y + total), 10f, 10f, fillPaint(fill))
            var cursor = y + padY
            if (titleH > 0) { titleAttr.draw(c, column.x + padX, cursor, innerWidth); cursor += titleH + titleGap }
            lineAttrs.forEachIndexed { i, a -> a.draw(c, column.x + padX, cursor, innerWidth); cursor += lineHeights[i] }
        }
    }

    /** Stacked lines (title, subtitle, dates and location, details) for narrow columns. */
    private fun stackedEntryItem(title: String, subtitle: String?, dates: String?, location: String?,
                                 bullets: List<String>, style: ResumeStyle, column: Column): Item {
        val parts = mutableListOf<Item>()
        if (title.isNotEmpty()) parts += textItem(Attr.entryTitle(title, style), column, 0f, true)
        if (subtitle != null) parts += textItem(Attr.body(subtitle, style), column, style.gap(1f), true)
        val meta = listOfNotNull(dates, location).joinToString("  •  ")
        if (meta.isNotEmpty()) parts += textItem(Attr.inline(meta, style, style.muted), column, style.gap(1f), false)
        for (b in bullets) parts += textItem(Attr.inline(b, style, style.ink), column, style.gap(2f), false)
        return composite(parts, 0f, 0f, spaceBefore = style.gap(8f), keepWithNext = false, bleeds = false)
    }

    // MARK: Pagination

    /** Flows items onto pages. Headings and entries stay with what follows them. */
    private fun paginate(items: List<Item>, firstTop: Float, top: Float, bottom: Float): List<List<Placement>> {
        val pages = mutableListOf(mutableListOf<Placement>())
        var y = firstTop
        for (i in items.indices) {
            val item = items[i]
            if (item.bleedsToTop && i == 0) {
                pages[0] += Placement(item, 0f)
                y = item.height
                continue
            }
            // This item plus up to two "keep with next" followers.
            var needed = item.height
            var j = i
            var chain = 0
            while (items[j].keepWithNext && j + 1 < items.size && chain < 2) {
                j++; chain++
                needed += items[j].spaceBefore + items[j].height
            }
            val pageIsEmpty = pages.last().isEmpty()
            var before = if (pageIsEmpty) 0f else item.spaceBefore
            if (!pageIsEmpty && y + before + needed > bottom) {
                pages += mutableListOf<Placement>()
                y = top
                before = 0f
            }
            y += before
            pages.last() += Placement(item, y)
            y += item.height
        }
        return pages
    }
}

/** Text styling for free-form blocks. The canvas and the PDF exporter both use this. */
object FreeformText {
    fun paint(block: Block): Txt {
        val size = block.fontSize.coerceIn(6.0, 72.0).toFloat()
        val tf = Fonts.make(false, if (block.isBold) 700 else 400, block.isItalic)
        val align = when (block.alignment) {
            1 -> android.text.Layout.Alignment.ALIGN_CENTER
            2 -> android.text.Layout.Alignment.ALIGN_OPPOSITE
            else -> android.text.Layout.Alignment.ALIGN_NORMAL
        }
        return Txt(block.text, size, tf, Colors.parse(block.colorHex), alignment = align)
    }

    /** Height needed to show all of the text at the given width. */
    fun height(block: Block, width: Float): Float {
        val probe = paint(block.copy(text = if (block.text.isEmpty()) " " else block.text))
        return ceil(probe.height(max(width, 20f))) + 2
    }

    fun draw(block: Block, c: Canvas) {
        when (block.kind) {
            BlockKind.text -> paint(block).draw(c, block.frame.x.toFloat(), block.frame.y.toFloat(), block.frame.w.toFloat())
            BlockKind.image -> {
                val data = block.imageData ?: return
                val bmp = BitmapFactory.decodeByteArray(data, 0, data.size) ?: return
                val fw = block.frame.w.toFloat(); val fh = block.frame.h.toFloat()
                val scale = min(fw / bmp.width, fh / bmp.height)
                val w = bmp.width * scale; val h = bmp.height * scale
                val cx = (block.frame.x + block.frame.w / 2).toFloat(); val cy = (block.frame.y + block.frame.h / 2).toFloat()
                c.drawBitmap(bmp, null, RectF(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2), Paint(Paint.FILTER_BITMAP_FLAG))
            }
        }
    }

    /** Downscales a picked photo so the saved resume stays small. Keeps the aspect ratio. */
    fun prepareImage(data: ByteArray, maxSide: Int = 1200): ByteArray? {
        val src = BitmapFactory.decodeByteArray(data, 0, data.size) ?: return null
        if (src.width <= 0 || src.height <= 0) return null
        val scale = min(1f, maxSide.toFloat() / max(src.width, src.height))
        val bmp = if (scale < 1f) Bitmap.createScaledBitmap(src, (src.width * scale).toInt(), (src.height * scale).toInt(), true) else src
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.JPEG, 80, out)
        return out.toByteArray()
    }
}
