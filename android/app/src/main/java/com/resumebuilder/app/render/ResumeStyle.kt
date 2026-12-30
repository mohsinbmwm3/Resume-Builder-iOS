package com.resumebuilder.app.render

import android.graphics.Color
import android.graphics.Typeface
import com.resumebuilder.app.data.Theme
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

enum class SectionDecoration { Rule, ShortRule, Bar, FilledBar, None }

enum class TemplateCategory { Color, Simple }

enum class PageFormat(val raw: String, val displayName: String, val width: Float, val height: Float) {
    UsLetter("usLetter", "US Letter", 612f, 792f),
    A4("a4", "A4", 595f, 842f);

    companion object { fun from(raw: String) = entries.firstOrNull { it.raw == raw } ?: UsLetter }
}

/** The 14 templates. Each is a set of traits the renderer reads, same as on iPhone. */
enum class ResumeTemplate(val raw: String, val displayName: String, val category: TemplateCategory) {
    Modern("modern", "Modern", TemplateCategory.Color),
    Accent("accent", "Accent", TemplateCategory.Color),
    Banner("banner", "Banner", TemplateCategory.Color),
    Sidebar("sidebar", "Sidebar", TemplateCategory.Color),
    Ribbon("ribbon", "Ribbon", TemplateCategory.Color),
    Profile("profile", "Profile", TemplateCategory.Color),
    Timeline("timeline", "Timeline", TemplateCategory.Color),
    Spotlight("spotlight", "Skills first", TemplateCategory.Color),
    Classic("classic", "Classic", TemplateCategory.Simple),
    Compact("compact", "Compact", TemplateCategory.Simple),
    Plain("plain", "Plain", TemplateCategory.Simple),
    Elegant("elegant", "Elegant", TemplateCategory.Simple),
    Concise("concise", "Concise", TemplateCategory.Simple),
    Executive("executive", "Executive", TemplateCategory.Simple);

    val supportsColor get() = category == TemplateCategory.Color
    val usesFill get() = this == Banner || this == Sidebar || this == Ribbon || this == Profile
    val supportsPhoto get() = this == Sidebar || this == Ribbon || this == Profile

    val isTwoColumn get() = this == Sidebar || this == Ribbon || this == Profile || this == Elegant
    val sidebarFilled get() = this == Sidebar || this == Ribbon
    val headerInColumn get() = this == Sidebar || this == Ribbon
    val usesSkillPills get() = this == Sidebar
    val sidebarFraction: Float
        get() = when (this) { Sidebar -> 0.32f; Ribbon -> 0.33f; Profile -> 0.34f; else -> 0.30f }

    val usesSerif get() = this == Compact || this == Executive
    val centeredHeader get() = this in setOf(Compact, Plain, Banner, Elegant, Executive)
    val usesTimeline get() = this == Timeline
    val skillsFirst get() = this == Spotlight
    val accentName get() = this == Modern || this == Timeline
    val grayName get() = this == Accent
    val uppercaseName get() = this == Accent || this == Elegant || this == Executive
    val accentContact get() = this == Accent
    val lightName get() = this == Elegant
    val nameKern: Float get() = when (this) { Elegant -> 3f; Executive -> 2f; Accent -> 0.6f; else -> 0f }
    val uppercaseHeadline get() = this == Elegant
    val headlineKern: Float get() = if (this == Elegant) 2f else 0f
    val accentSections get() = this in setOf(Modern, Accent, Profile, Ribbon, Timeline, Spotlight)

    val sectionDecoration: SectionDecoration
        get() = when (this) {
            Classic, Modern, Compact, Profile, Elegant, Timeline, Executive -> SectionDecoration.Rule
            Plain, Accent -> SectionDecoration.None
            Banner, Sidebar, Spotlight -> SectionDecoration.Bar
            Concise -> SectionDecoration.ShortRule
            Ribbon -> SectionDecoration.FilledBar
        }
    val uppercaseSections get() = this != Plain
    val headerRule get() = this in setOf(Plain, Accent, Concise, Executive)
    val headerBand get() = this == Banner

    val sectionKern: Float
        get() = when (this) { Modern -> 1.2f; Accent -> 0.5f; Elegant -> 1.0f; Executive -> 1.4f; Plain -> 0f; else -> 0.6f }

    val spacingFactor: Float
        get() = when (this) { Compact -> 0.8f; Concise -> 0.78f; Executive -> 1.05f; Plain -> 0.95f; else -> 1f }

    companion object {
        val colorTemplates = entries.filter { it.category == TemplateCategory.Color }
        val simpleTemplates = entries.filter { it.category == TemplateCategory.Simple }
        fun from(raw: String) = entries.firstOrNull { it.raw == raw } ?: Classic
    }
}

/** Colors as ARGB ints, with the same helpers as the iPhone code. */
object Colors {
    fun parse(hex: String): Int {
        val s = hex.trim().removePrefix("#")
        if (s.length != 6) return Color.rgb(79, 70, 229)
        return s.toLongOrNull(16)?.let { Color.rgb(((it shr 16) and 0xFF).toInt(), ((it shr 8) and 0xFF).toInt(), (it and 0xFF).toInt()) }
            ?: Color.rgb(79, 70, 229)
    }

    fun hex(c: Int) = String.format("#%02X%02X%02X", Color.red(c), Color.green(c), Color.blue(c))
    fun white(a: Float = 1f, alpha: Float = 1f) = Color.argb((alpha * 255).roundToInt(), (a * 255).roundToInt(), (a * 255).roundToInt(), (a * 255).roundToInt())
    fun gray(white: Float) = white(white)
    fun withAlpha(c: Int, alpha: Float) = Color.argb((alpha * 255).roundToInt(), Color.red(c), Color.green(c), Color.blue(c))

    fun luminance(c: Int): Float =
        0.2126f * Color.red(c) / 255f + 0.7152f * Color.green(c) / 255f + 0.0722f * Color.blue(c) / 255f

    /** Same hue, less brightness (HSB), amount 0..1. */
    fun darkened(c: Int, amount: Float): Int {
        val hsv = FloatArray(3)
        Color.colorToHSV(c, hsv)
        hsv[2] = max(0f, hsv[2] * (1 - amount))
        return Color.HSVToColor(hsv)
    }

    /** Mixes toward white. 0 keeps the color, 1 is white. */
    fun tinted(c: Int, amount: Float): Int {
        fun mix(v: Int) = ((v / 255f + (1 - v / 255f) * amount) * 255f).roundToInt().coerceIn(0, 255)
        return Color.rgb(mix(Color.red(c)), mix(Color.green(c)), mix(Color.blue(c)))
    }

    fun readableDark(c: Int, maxLuminance: Float): Int {
        var color = c
        var steps = 0
        while (luminance(color) > maxLuminance && steps < 12) {
            color = darkened(color, 0.1f)
            steps++
        }
        return color
    }
}

/** Everything the renderer needs: fonts, colors, metrics. Colors are fixed so a PDF looks the same in any appearance. */
data class ResumeStyle(
    val template: ResumeTemplate,
    val accent: Int,
    val bodySize: Float,
    val margin: Float,
    val spacing: Float,
    val pageFormat: PageFormat,
    val useGradient: Boolean = true,
    /** True while drawing on a filled sidebar, which flips text to light colors. */
    val onDark: Boolean = false
) {
    companion object {
        val paperInk = Colors.gray(0.07f)
        val paperMuted = Colors.gray(0.35f)
        val neutralRule = Colors.gray(0.55f)
        const val bulletIndent = 6f
        const val bulletTextOffset = 16f

        fun make(template: ResumeTemplate, accentHex: String, bodySize: Double, margin: Double, spacing: Double,
                 pageFormat: PageFormat, useGradient: Boolean = true) =
            ResumeStyle(template, Colors.parse(accentHex), bodySize.coerceIn(9.0, 13.0).toFloat(),
                margin.coerceIn(24.0, 72.0).toFloat(), spacing.coerceIn(0.6, 1.6).toFloat(), pageFormat, useGradient)

        fun from(theme: Theme) = make(ResumeTemplate.from(theme.template), theme.accentHex, theme.bodySize,
            theme.marginPt, theme.spacingScale, PageFormat.from(theme.pageFormat), theme.useGradient)

        val fallback = make(ResumeTemplate.Classic, "#4F46E5", 11.0, 48.0, 1.0, PageFormat.UsLetter)
    }

    /** A stable description of every visual setting. Used as a cache key. */
    val signature: String
        get() {
            val colorPart = if (template.supportsColor) "${Colors.hex(accent)}|$useGradient" else "bw"
            return "${template.raw}|$colorPart|$bodySize|$margin|$spacing|${pageFormat.raw}"
        }

    val nameSize get() = bodySize * 2f
    val headlineSize get() = bodySize * 1.2f
    val sectionSize get() = bodySize * 1.05f
    val smallSize get() = max(8f, bodySize - 1f)

    val pageWidth get() = pageFormat.width
    val pageHeight get() = pageFormat.height
    val contentWidth get() = pageFormat.width - margin * 2
    val sidebarWidth get() = pageFormat.width * template.sidebarFraction
    val columnPadding get() = max(18f, margin * 0.5f)

    fun gap(base: Float) = base * spacing * template.spacingFactor

    val accentText get() = Colors.readableDark(accent, 0.28f)
    val ink get() = if (onDark) Color.WHITE else paperInk
    val muted get() = if (onDark) Colors.white(1f, 0.78f) else paperMuted
    val linkColor get() = if (onDark) Color.WHITE else if (template.supportsColor) accentText else paperInk
    val underlineLinks get() = !template.supportsColor && !onDark
    val contactColor get() = if (onDark) muted else if (template.accentContact) accentText else paperMuted
    val nameColor: Int
        get() = when {
            onDark -> Color.WHITE
            template.accentName -> accentText
            template.grayName -> Colors.gray(0.33f)
            else -> paperInk
        }
    val sectionColor get() = if (onDark) Color.WHITE else if (template.accentSections) accentText else paperInk
    val ruleColor get() = if (onDark) Colors.white(1f, 0.6f) else if (template.accentSections) accentText else neutralRule
    val barColor get() = if (template.supportsColor) accentText else paperInk

    /** Two stops for dark fills (sidebars, Profile header). Equal stops are a solid fill. */
    val fillColors: IntArray
        get() = if (useGradient) intArrayOf(Colors.readableDark(accent, 0.22f), Colors.readableDark(accent, 0.09f))
        else Colors.readableDark(accent, 0.15f).let { intArrayOf(it, it) }

    /** Two stops for light bands behind dark text (Banner, Sidebar name band). */
    val bandColors: IntArray
        get() = if (useGradient) intArrayOf(Colors.tinted(accent, 0.80f), Colors.tinted(accent, 0.93f))
        else Colors.tinted(accent, 0.88f).let { intArrayOf(it, it) }

    val titleBarFill get() = Colors.tinted(accent, 0.84f)
    val pillFill get() = Colors.white(1f, 0.9f)

    fun onSidebar() = copy(onDark = true)
    fun onPaper() = copy(onDark = false)

    /** weight: 300 light, 400 regular, 500 medium, 600 semibold, 700 bold. */
    fun typeface(weight: Int = 400, italic: Boolean = false): Typeface = Fonts.make(template.usesSerif, weight, italic)
}

object Fonts {
    fun make(serif: Boolean, weight: Int, italic: Boolean): Typeface {
        val family = if (serif) "serif" else "sans-serif"
        val base = Typeface.create(family, Typeface.NORMAL)
        return if (android.os.Build.VERSION.SDK_INT >= 28) {
            Typeface.create(base, weight, italic)
        } else {
            val bold = weight >= 600
            Typeface.create(family, when { bold && italic -> Typeface.BOLD_ITALIC; bold -> Typeface.BOLD; italic -> Typeface.ITALIC; else -> Typeface.NORMAL })
        }
    }
}

internal fun clamp01(v: Float) = min(1f, max(0f, v))
