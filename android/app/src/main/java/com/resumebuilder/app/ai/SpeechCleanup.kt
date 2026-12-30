package com.resumebuilder.app.ai

/** What a spoken description should become. */
enum class SpeechTarget { Bullets, Summary, Title }

/** Rule-based clean-up of a spoken transcript. Used on its own, and as a safety net around the AI's output. */
object SpeechCleanup {
    private val fillers = listOf(
        Regex("(?i)\\b(?:um+|uh+|erm|hmm+|er)\\b,?"),
        Regex("(?i)\\byou know,?"),
        Regex("(?i)\\bi mean,?"),
        Regex("(?i)\\b(?:so|okay|ok|well),\\s+")
    )

    fun clean(transcript: String, target: SpeechTarget): List<String> {
        var text = transcript
        for (p in fillers) text = text.replace(p, " ")
        text = text.replace(Regex("\\s{2,}"), " ").trim()
        if (text.isEmpty()) return emptyList()
        return when (target) {
            SpeechTarget.Title -> {
                val first = text.split('.', ',', ';', '!', '?').firstOrNull() ?: text
                val stripped = first.replace(
                    Regex("(?i)^(?:i(?:['’]m| am| was)(?: a| an| the)?|my (?:job )?title is|i work as(?: a| an)?|working as(?: a| an)?)\\s+"), ""
                ).trim()
                listOf(titleCase(stripped))
            }
            SpeechTarget.Summary -> listOf(sentenceCase(dropLeadingI(text)))
            SpeechTarget.Bullets -> {
                val marked = text.replace(Regex("(?i)\\band then\\b"), ".").replace(Regex("(?<=[.!?])\\s+"), "\n")
                marked.split('\n').map { dropLeadingI(it.trim(' ', '.')) }.filter { it.length > 2 }.map(::sentenceCase)
            }
        }
    }

    /** "I led a team" becomes "led a team". Resume bullets don't use "I". */
    fun dropLeadingI(s: String): String = s
        .replace(Regex("(?i)^(?:(?:so|and|also|then|well|okay|ok),?\\s+)+"), "")
        .replace(Regex("(?i)^i(?:['’]ve| have| also| then)?\\s+"), "")

    fun sentenceCase(s: String): String {
        var t = s.trim()
        if (t.isEmpty()) return t
        t = t.replaceFirstChar { it.uppercase() }
        if (t.last() !in ".!?") t += "."
        return t
    }

    fun titleCase(s: String): String {
        val small = setOf("of", "and", "the", "for", "in", "at", "to", "a", "an", "or")
        return s.split(' ').filter { it.isNotEmpty() }.mapIndexed { i, w ->
            when {
                w.any { it.isUpperCase() } -> w   // keep acronyms and mixed case such as iOS or QA as spoken
                i > 0 && w.lowercase() in small -> w.lowercase()
                else -> w.replaceFirstChar { it.uppercase() }
            }
        }.joinToString(" ")
    }
}
