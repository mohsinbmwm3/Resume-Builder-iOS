package com.resumebuilder.app.cover

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.text.Layout
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextPaint
import android.text.style.ForegroundColorSpan
import android.text.style.RelativeSizeSpan
import android.text.style.StyleSpan
import com.resumebuilder.app.data.CoverLetter
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.render.Colors
import com.resumebuilder.app.render.PageFormat
import com.resumebuilder.app.render.ResumeTemplate
import java.io.ByteArrayOutputStream
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlin.math.max

enum class CoverLetterStyle(val raw: String, val title: String) {
    Classic("classic", "Classic"), Modern("modern", "Modern"), Executive("executive", "Executive");

    companion object {
        fun from(raw: String) = entries.firstOrNull { it.raw == raw } ?: Classic

        /** Picks the letter style that goes with a resume template, so the two look like a set. */
        fun matching(t: ResumeTemplate) = when {
            t.usesFill -> Modern
            t.supportsColor -> Executive
            else -> Classic
        }
    }
}

enum class CoverLetterTone(val raw: String, val title: String) {
    Professional("professional", "Professional"), Friendly("friendly", "Friendly"), Confident("confident", "Confident");

    companion object { fun from(raw: String) = entries.firstOrNull { it.raw == raw } ?: Professional }
}

val CoverLetter.style get() = CoverLetterStyle.from(styleRaw)
val CoverLetter.tone get() = CoverLetterTone.from(toneRaw)

/** "Acme · Senior iOS Engineer", or whichever parts exist. */
val CoverLetter.displayTitle: String
    get() {
        val parts = listOf(companyName, role).map { it.trim() }.filter { it.isNotEmpty() }
        return if (parts.isEmpty()) title else parts.joinToString(" · ")
    }

/** Fills the sender, style and color from a resume. */
fun CoverLetter.applying(resume: Resume): CoverLetter {
    val t = ResumeTemplate.from(resume.theme.template)
    return copy(
        resumeID = resume.id, sender = resume.person, styleRaw = CoverLetterStyle.matching(t).raw,
        accentHex = if (t.supportsColor) resume.theme.accentHex else accentHex,
        pageFormatRaw = resume.theme.pageFormat
    )
}

/** Text rules for letters: tidying model output, and a draft that needs no AI. */
object CoverLetterText {
    private val signOffs = listOf("sincerely", "best regards", "kind regards", "regards", "best", "yours sincerely", "thank you")
    private fun trimPunct(s: String) = s.lowercase().trim(',', '.', ' ')

    /** Removes a greeting or sign-off the model added anyway, and normalizes paragraph breaks. */
    fun tidy(raw: String): String {
        val lines = raw.replace("\r\n", "\n").split("\n").map { it.trim() }.toMutableList()
        while (lines.isNotEmpty() && lines.first().isEmpty()) lines.removeAt(0)
        if (lines.isNotEmpty() && lines.first().lowercase().startsWith("dear ")) lines.removeAt(0)

        fun isSignOff(s: String) = trimPunct(s) in signOffs
        val nonEmpty = lines.withIndex().filter { it.value.isNotEmpty() }
        if (nonEmpty.size >= 2) {
            val name = nonEmpty.last(); val before = nonEmpty[nonEmpty.size - 2]
            if (isSignOff(before.value) && name.value.split(" ").filter { it.isNotEmpty() }.size <= 4) {
                while (lines.size > before.index) lines.removeAt(lines.size - 1)
            }
        }
        while (lines.isNotEmpty()) {
            val last = lines.last()
            if (last.isEmpty() || trimPunct(last) in signOffs) lines.removeAt(lines.size - 1) else break
        }
        return lines.joinToString("\n").split("\n\n")
            .map { it.replace("\n", " ").trim() }.filter { it.isNotEmpty() }.joinToString("\n\n")
    }

    /** A plain, honest draft built from the resume and job details. Used when AI isn't available. */
    fun fallbackDraft(headline: String, company: String, role: String, tone: CoverLetterTone): String {
        val c = company.trim(); val r = role.trim()
        val roleText = if (r.isEmpty()) "the position" else "the $r position"
        val companyText = if (c.isEmpty()) "your team" else c
        val h = headline.trim()
        val who = if (h.isEmpty()) "a motivated professional" else "a " + h.replaceFirstChar { it.lowercase() }
        val (open, close) = when (tone) {
            CoverLetterTone.Professional ->
                "I am writing to apply for $roleText at $companyText. As $who, I believe my background is a strong match for what you are looking for." to
                    "I would welcome the opportunity to discuss how I can contribute to $companyText. Thank you for your time and consideration."
            CoverLetterTone.Friendly ->
                "I was excited to see $roleText at $companyText, and I'd love to be considered. As $who, this feels like a great fit." to
                    "I'd really enjoy the chance to chat about how I could help $companyText. Thanks so much for taking a look at my application."
            CoverLetterTone.Confident ->
                "I'm applying for $roleText at $companyText because I deliver results. As $who, I can contribute from day one." to
                    "I'd like to talk about what I can do for $companyText. I look forward to hearing from you."
        }
        val middle = "[Add two or three sentences about the experience and results from your resume that best match this role.]"
        return listOf(open, middle, close).joinToString("\n\n")
    }
}

/** Draws a cover letter as a PDF. The header changes with the style, and the body flows onto extra pages if it's long. */
object CoverLetterPdf {
    private const val margin = 64f

    fun makeData(letter: CoverLetter): ByteArray {
        val format = PageFormat.from(letter.pageFormatRaw)
        val pw = format.width; val ph = format.height
        val accent = Colors.parse(letter.accentHex)
        val style = letter.style
        val contentWidth = pw - margin * 2
        val body = bodyText(letter, style, accent)
        val paint = TextPaint(TextPaint.ANTI_ALIAS_FLAG).apply {
            textSize = if (style == CoverLetterStyle.Classic) 11.5f else 11f
            color = Color.BLACK
            typeface = if (style == CoverLetterStyle.Classic) Typeface.create("serif", Typeface.NORMAL) else Typeface.create("sans-serif", Typeface.NORMAL)
        }
        val layout = StaticLayout.Builder.obtain(body, 0, body.length, paint, contentWidth.toInt())
            .setLineSpacing(3.5f, 1f).setIncludePad(false).setAlignment(Layout.Alignment.ALIGN_NORMAL).build()

        val pdf = PdfDocument()
        var page = 0
        var line = 0
        while (true) {
            val info = PdfDocument.PageInfo.Builder(pw.toInt(), ph.toInt(), page + 1).create()
            val p = pdf.startPage(info)
            val c = p.canvas
            c.drawColor(Color.WHITE)
            var top = margin
            if (page == 0) top = drawHeader(c, letter, style, accent, pw) + 22
            val available = max(60f, ph - margin - top)

            // Take as many whole lines as fit on this page.
            val startTop = layout.getLineTop(line)
            var end = line
            while (end < layout.lineCount && layout.getLineBottom(end) - startTop <= available) end++
            if (end == line) end = line + 1
            c.save()
            c.clipRect(margin, top, margin + contentWidth, top + available)
            c.translate(margin, top - startTop)
            layout.draw(c)
            c.restore()
            pdf.finishPage(p)

            line = end
            page++
            if (line >= layout.lineCount || page >= 12) break
        }
        val out = ByteArrayOutputStream()
        pdf.writeTo(out)
        pdf.close()
        return out.toByteArray()
    }

    private fun darker(color: Int, by: Float = 0.35f) =
        Color.rgb((Color.red(color) * (1 - by)).toInt(), (Color.green(color) * (1 - by)).toInt(), (Color.blue(color) * (1 - by)).toInt())

    private fun text(c: Canvas, s: String, size: Float, bold: Boolean, color: Int, x: Float, y: Float, width: Float) {
        if (s.isEmpty()) return
        val p = TextPaint(TextPaint.ANTI_ALIAS_FLAG).apply {
            textSize = size; this.color = color
            typeface = Typeface.create("sans-serif", if (bold) Typeface.BOLD else Typeface.NORMAL)
        }
        val shown = android.text.TextUtils.ellipsize(s, p, width, android.text.TextUtils.TruncateAt.END).toString()
        c.drawText(shown, x, y - p.fontMetrics.ascent, p)
    }

    /** Draws the sender block and returns the y where it ends. */
    private fun drawHeader(c: Canvas, letter: CoverLetter, style: CoverLetterStyle, accent: Int, pw: Float): Float {
        val s = letter.sender
        val name = s.fullName.trim()
        val contact = listOf(s.email, s.phone, s.location).map { it.trim() }.filter { it.isNotEmpty() }.joinToString("  •  ")
        val width = pw - margin * 2
        val line = Paint(Paint.ANTI_ALIAS_FLAG)
        when (style) {
            CoverLetterStyle.Classic -> {
                val y = margin
                text(c, name, 20f, true, Color.BLACK, margin, y, width)
                text(c, contact, 10f, false, Color.DKGRAY, margin, y + 28, width)
                line.color = Color.BLACK; line.strokeWidth = 0.6f
                c.drawLine(margin, y + 50, pw - margin, y + 50, line)
                return y + 52
            }
            CoverLetterStyle.Modern -> {
                val band = 112f
                line.color = darker(accent); line.style = Paint.Style.FILL
                c.drawRect(RectF(0f, 0f, pw, band), line)
                text(c, name, 24f, true, Color.WHITE, margin, 30f, width)
                text(c, contact, 10f, false, Color.argb(230, 255, 255, 255), margin, 66f, width)
                return band
            }
            CoverLetterStyle.Executive -> {
                val y = margin
                val tone = darker(accent, 0.15f)
                text(c, name, 22f, true, tone, margin, y, width)
                text(c, contact, 10f, false, Color.DKGRAY, margin, y + 30, width)
                line.color = tone; line.style = Paint.Style.FILL
                c.drawRect(RectF(margin, y + 52, margin + width, y + 54), line)
                return y + 54
            }
        }
    }

    private fun bodyText(letter: CoverLetter, style: CoverLetterStyle, accent: Int): CharSequence {
        val sb = SpannableStringBuilder()
        fun add(text: String, bold: Boolean = false, color: Int? = null, gapAfter: Boolean = true) {
            val start = sb.length
            sb.append(text).append("\n")
            if (bold) sb.setSpan(StyleSpan(Typeface.BOLD), start, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            if (color != null) sb.setSpan(ForegroundColorSpan(color), start, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            if (gapAfter) {   // paragraph spacing: a half-height blank line
                val g = sb.length
                sb.append("\n")
                sb.setSpan(RelativeSizeSpan(0.55f), g, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
        }
        val date = DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).format(letter.date.atZone(ZoneId.systemDefault()))
        add(date)

        val manager = letter.hiringManager.trim()
        val company = letter.companyName.trim()
        val role = letter.role.trim()
        val recipient = mutableListOf(manager.ifEmpty { "Hiring Manager" })
        if (company.isNotEmpty()) recipient += company
        add(recipient.joinToString("\n"))
        if (role.isNotEmpty()) add("Re: $role", bold = true, color = if (style == CoverLetterStyle.Classic) Color.BLACK else darker(accent, 0.15f))
        add(if (manager.isEmpty()) "Dear Hiring Manager," else "Dear $manager,")
        letter.body.split("\n\n").map { it.trim() }.filter { it.isNotEmpty() }.forEach { add(it) }
        add("Sincerely,")
        val signature = letter.sender.fullName.trim()
        if (signature.isNotEmpty()) add(signature, bold = true, gapAfter = false)
        return sb
    }
}
