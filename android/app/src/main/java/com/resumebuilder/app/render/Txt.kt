package com.resumebuilder.app.render

import android.graphics.Canvas
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import kotlin.math.ceil
import kotlin.math.max

/**
 * A styled piece of text that can be measured and drawn, like an attributed string on iPhone.
 * Heights are rounded up so measured and drawn sizes agree.
 */
class Txt(
    val text: String,
    val size: Float,
    val typeface: Typeface,
    val color: Int,
    val kern: Float = 0f,
    val centered: Boolean = false,
    val alignment: Layout.Alignment? = null,
    /** Extra space between lines (not after the last one). */
    val lineSpacing: Float = 0f,
    val underline: Boolean = false
) {
    val paint: TextPaint = TextPaint(TextPaint.ANTI_ALIAS_FLAG).apply {
        textSize = size
        typeface = this@Txt.typeface
        color = this@Txt.color
        letterSpacing = if (size > 0) kern / size else 0f
        isUnderlineText = underline
    }

    private fun align() = alignment ?: if (centered) Layout.Alignment.ALIGN_CENTER else Layout.Alignment.ALIGN_NORMAL

    fun layout(width: Float): StaticLayout =
        StaticLayout.Builder.obtain(text, 0, text.length, paint, max(1, width.toInt()))
            .setAlignment(align())
            .setLineSpacing(lineSpacing, 1f)
            .setIncludePad(false)
            .build()

    /** Height of the text wrapped at [width]. */
    fun height(width: Float): Float {
        if (text.isEmpty()) return 0f
        val l = layout(width)
        val trailing = if (l.lineCount > 0) lineSpacing else 0f
        return ceil(l.height - trailing)
    }

    /** Width of the text on one line. */
    val naturalWidth: Float get() = ceil(paint.measureText(text))

    /** Height of one line. */
    val lineHeight: Float get() = ceil(paint.fontMetrics.let { it.descent - it.ascent })

    /** Draws wrapped text with its top-left at (x, y). */
    fun draw(c: Canvas, x: Float, y: Float, width: Float) {
        if (text.isEmpty()) return
        c.save()
        c.translate(x, y)
        layout(width).draw(c)
        c.restore()
    }

    /** Draws on one line with its top-left at (x, y). */
    fun drawAt(c: Canvas, x: Float, y: Float) {
        if (text.isEmpty()) return
        c.drawText(text, x, y - paint.fontMetrics.ascent, paint)
    }
}

/** Builders for each kind of resume text. Fonts, sizes and colors follow the style, template and column. */
object Attr {
    fun name(text: String, s: ResumeStyle, centered: Boolean): Txt {
        val shown = if (s.template.uppercaseName) text.uppercase() else text
        return Txt(shown, s.nameSize, s.typeface(if (s.template.lightName) 300 else 700), s.nameColor,
            kern = s.template.nameKern, centered = centered)
    }

    fun headline(text: String, s: ResumeStyle, centered: Boolean): Txt {
        if (s.template.uppercaseHeadline) {
            return Txt(text.uppercase(), s.headlineSize * 0.78f, s.typeface(500), s.muted,
                kern = s.template.headlineKern, centered = centered)
        }
        return Txt(text, s.headlineSize, s.typeface(500), s.ink, centered = centered)
    }

    fun section(text: String, s: ResumeStyle): Txt {
        val upper = s.template.uppercaseSections || s.onDark
        val isPlain = s.template == ResumeTemplate.Plain && !s.onDark
        return Txt(if (upper) text.uppercase() else text,
            if (isPlain) s.sectionSize + 1 else s.sectionSize,
            s.typeface(if (isPlain) 700 else 600), s.sectionColor,
            kern = if (s.onDark) 0.8f else s.template.sectionKern)
    }

    fun entryTitle(text: String, s: ResumeStyle) = Txt(text, s.bodySize, s.typeface(600), s.ink)
    fun entryDates(text: String, s: ResumeStyle) = Txt(text, s.bodySize, s.typeface(), s.muted)
    fun entrySubtitle(text: String, s: ResumeStyle) = Txt(text, s.bodySize, s.typeface(italic = true), s.ink)
    fun entryLocation(text: String, s: ResumeStyle) = Txt(text, s.bodySize, s.typeface(), s.muted)

    /** Body paragraph (summary text, sidebar lines). */
    fun body(text: String, s: ResumeStyle) = Txt(text, s.bodySize, s.typeface(), s.ink, lineSpacing = s.gap(2f))

    /** Bullet text only. The glyph is drawn separately so wrapped lines hang under the text. */
    fun bulletText(text: String, s: ResumeStyle) = Txt(text, s.bodySize, s.typeface(), s.ink, lineSpacing = s.gap(1.5f))
    fun bulletGlyph(s: ResumeStyle) = Txt("•", s.bodySize, s.typeface(), s.ink)

    /** Small single-style text (contact rows, footers, sidebar contact lines). */
    fun inline(text: String, s: ResumeStyle, color: Int, underline: Boolean = false) =
        Txt(text, s.smallSize, s.typeface(), color, underline = underline)
}
