package com.resumebuilder.app.ats

import com.resumebuilder.app.data.ContactValidation
import com.resumebuilder.app.data.SectionKind
import com.resumebuilder.app.render.ResumeDocument
import kotlin.math.roundToInt

/** Compares a resume against a job description, on the device. It's a guide, not a real ATS. */
class ATSReport(
    /** 0..100. Share of the job description's weighted keywords found in the resume. */
    val score: Int,
    val matched: List<String>,
    val missing: List<String>,
    val checks: List<Check>
) {
    enum class Status { Pass, Warn, Fail }
    class Check(val status: Status, val title: String, val detail: String)
}

object ATSAnalyzer {
    fun analyze(jobDescription: String, doc: ResumeDocument): ATSReport {
        val keywords = extractKeywords(jobDescription, 30)
        val resumeTokens = tokens(resumeText(doc)).map(::normalize).toSet()
        val matched = mutableListOf<String>(); val missing = mutableListOf<String>()
        var matchedWeight = 0; var totalWeight = 0
        for ((word, weight) in keywords) {
            totalWeight += weight
            if (normalize(word) in resumeTokens) { matched += word; matchedWeight += weight } else missing += word
        }
        val score = if (totalWeight == 0) 0 else (matchedWeight.toDouble() / totalWeight * 100).roundToInt()
        return ATSReport(score, matched, missing, structureChecks(doc))
    }

    /** Most frequent meaningful words in the posting, with their counts as weights. */
    fun extractKeywords(text: String, limit: Int): List<Pair<String, Int>> {
        val counts = HashMap<String, Int>(); val display = HashMap<String, String>()
        for (token in tokens(text)) {
            val lower = token.lowercase()
            if (!isMeaningful(lower)) continue
            val key = normalize(lower)
            counts[key] = (counts[key] ?: 0) + 1
            display.putIfAbsent(key, lower)
        }
        return counts.entries.sortedWith { a, b -> if (a.value != b.value) b.value.compareTo(a.value) else a.key.compareTo(b.key) }
            .take(limit).mapNotNull { (k, c) -> display[k]?.let { it to minOf(c, 5) } }
    }

    /** Splits on anything that isn't a letter or digit, but keeps + # . inside words so "c++", "c#" and "node.js" survive. */
    fun tokens(text: String): List<String> {
        val out = mutableListOf<String>()
        val current = StringBuilder()
        fun flush() {
            var t = current.toString()
            t = t.trimStart('.', '\'').trimEnd('.', '\'')
            if (t.isNotEmpty()) out += t
            current.clear()
        }
        for (ch in text) {
            if (ch.isLetterOrDigit() || ch == '+' || ch == '#' || ch == '.' || ch == '\'') current.append(ch) else flush()
        }
        flush()
        return out
    }

    /** Light plural and verb-ending folding so "services" matches "service" and "managing" matches "manage". */
    fun normalize(word: String): String {
        var w = word.lowercase()
        w = when {
            w.length > 5 && w.endsWith("ing") -> w.dropLast(3)
            w.length > 4 && w.endsWith("ed") -> w.dropLast(2)
            w.length > 4 && w.endsWith("es") -> w.dropLast(2)
            w.length > 3 && w.endsWith("s") && !w.endsWith("ss") -> w.dropLast(1)
            else -> w
        }
        if (w.length > 3 && w.endsWith("e")) w = w.dropLast(1)
        return w
    }

    private val shortOk = setOf("ai", "ml", "qa", "ui", "ux", "go", "c#", "hr", "ci", "cd")

    private fun isMeaningful(word: String): Boolean {
        if (word.length < 2) return false
        if (word.all { it.isDigit() }) return false
        if (word.length == 2 && word.none { it in "+#." } && word !in shortOk) return false
        return word !in stopwords
    }

    private val stopwords = setOf(
        "the", "and", "for", "with", "you", "your", "our", "are", "will", "that", "this", "have", "has", "from",
        "all", "any", "can", "not", "but", "who", "what", "when", "where", "why", "how", "their", "they", "them",
        "was", "were", "been", "being", "into", "out", "about", "also", "more", "most", "such", "than", "then",
        "etc", "per", "via", "within", "across", "able", "ability", "including", "include", "includes", "must",
        "should", "would", "could", "may", "might", "each", "other", "others", "both", "well", "new", "use", "using",
        "used", "work", "working", "works", "team", "teams", "role", "job", "company", "position", "candidate",
        "candidates", "looking", "join", "help", "build", "strong", "good", "great", "excellent", "plus", "least",
        "year", "years", "experience", "experienced", "required", "requirements", "preferred", "responsibilities",
        "qualifications", "skills", "skill", "knowledge", "understanding", "employer", "equal", "opportunity",
        "benefits", "salary", "apply", "application", "location", "remote", "full", "time", "part", "day", "days",
        "while", "these", "those", "its", "it's", "we", "us", "is", "as", "at", "be", "by", "do", "if", "in", "of",
        "on", "or", "so", "to", "an", "a", "i", "me", "my", "he", "she", "his", "her", "own", "over", "under",
        "high", "make", "ensure", "provide", "support", "related", "relevant", "various", "key", "like", "one",
        "two", "three", "among", "between", "through", "after", "before", "during", "etc.", "e.g", "i.e", "ie", "eg"
    )

    fun resumeText(doc: ResumeDocument): String {
        val parts = mutableListOf(doc.name, doc.headline)
        for (b in doc.blocks) {
            parts += b.title
            for (n in b.nodes) when (n) {
                is ResumeDocument.Node.Entry -> { parts += n.title; n.subtitle?.let { parts += it } }
                is ResumeDocument.Node.Paragraph -> parts += n.text
                is ResumeDocument.Node.Bullet -> parts += n.text
            }
        }
        return parts.joinToString("\n")
    }

    fun structureChecks(doc: ResumeDocument): List<ATSReport.Check> {
        val checks = mutableListOf<ATSReport.Check>()
        fun add(s: ATSReport.Status, title: String, detail: String) { checks += ATSReport.Check(s, title, detail) }
        val P = ATSReport.Status.Pass; val W = ATSReport.Status.Warn; val F = ATSReport.Status.Fail

        if (doc.email != null) add(P, "Email", "A valid email address is listed.") else add(F, "Email", "Add a valid email address so recruiters can reach you.")
        if (doc.contactParts.any { ContactValidation.isValidPhone(it) }) add(P, "Phone", "A phone number is listed.") else add(W, "Phone", "Consider adding a phone number.")

        val kinds = doc.blocks.map { it.kind }.toSet()
        add(if (SectionKind.Experience in kinds) P else F, "Experience section", if (SectionKind.Experience in kinds) "Found." else "Most systems expect a work experience section.")
        add(if (SectionKind.Education in kinds) P else W, "Education section", if (SectionKind.Education in kinds) "Found." else "Add education, even if brief.")
        add(if (SectionKind.Skills in kinds) P else W, "Skills section", if (SectionKind.Skills in kinds) "Found." else "A skills section helps keyword matching.")

        val bullets = doc.blocks.flatMap { it.nodes }.filterIsInstance<ResumeDocument.Node.Bullet>().map { it.text }
        if (bullets.isEmpty()) add(W, "Achievements", "Use bullet points to describe what you did.")
        else {
            val withNumbers = bullets.count { b -> b.any { it.isDigit() } }
            val share = withNumbers.toDouble() / bullets.size
            add(if (share >= 0.25) P else W, "Measurable results",
                if (share >= 0.25) "$withNumbers of ${bullets.size} bullets include numbers." else "Only $withNumbers of ${bullets.size} bullets include numbers. Add metrics where you can.")
            val long = bullets.count { it.length > 220 }
            if (long > 0) add(W, "Bullet length", "$long bullet(s) run over 220 characters. Shorter reads better.")
        }

        val words = tokens(resumeText(doc)).size
        when {
            words < 150 -> add(W, "Length", "About $words words. Most resumes land between 300 and 700.")
            words > 900 -> add(W, "Length", "About $words words. Consider trimming to one or two pages.")
            else -> add(P, "Length", "About $words words.")
        }
        return checks
    }
}
