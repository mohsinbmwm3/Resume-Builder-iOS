package com.resumebuilder.app.data

import java.net.URI

/** Validation and clean-up for contact fields. Every field is optional; problems never block export. */
object ContactValidation {
    private val emailPattern = Regex("^[A-Za-z0-9._%+\\-]+@[A-Za-z0-9\\-]+(\\.[A-Za-z0-9\\-]+)*\\.[A-Za-z]{2,}$")

    fun isValidEmail(value: String): Boolean {
        val t = value.trim()
        return t.length <= 254 && emailPattern.matches(t)
    }

    fun sanitizeEmail(value: String) = value.filter { !it.isWhitespace() }

    fun emailError(value: String): String? {
        val t = value.trim()
        return if (t.isEmpty() || isValidEmail(t)) null else "Enter a valid email, like name@example.com."
    }

    private const val phoneAllowed = "0123456789+-(). "

    fun sanitizePhone(value: String): String {
        val out = StringBuilder()
        for (ch in value) {
            if (ch !in phoneAllowed) continue
            if (ch == '+' && out.isNotEmpty()) continue
            out.append(ch)
        }
        return out.toString().take(24)
    }

    fun digitCount(value: String) = value.count { it.isDigit() }
    fun isValidPhone(value: String) = digitCount(value) in 7..15

    fun phoneError(value: String): String? {
        val t = value.trim()
        if (t.isEmpty() || isValidPhone(t)) return null
        return if (digitCount(t) < 7) "Phone numbers need at least 7 digits." else "Phone numbers can have at most 15 digits."
    }

    /** An http(s) address, adding https:// when the scheme is missing. Null when it can't be a web address. */
    fun normalizedUrl(value: String): String? {
        var t = value.trim()
        if (t.isEmpty() || t.contains(' ')) return null
        if (!t.contains("://")) t = "https://$t"
        val uri = runCatching { URI(t) }.getOrNull() ?: return null
        val scheme = uri.scheme?.lowercase() ?: return null
        val host = uri.host ?: return null
        if (scheme != "http" && scheme != "https") return null
        if (!host.contains('.') || host.startsWith('.') || host.endsWith('.')) return null
        return t
    }

    fun hostOf(url: String): String? = runCatching { URI(url).host }.getOrNull()

    fun urlError(value: String): String? {
        val t = value.trim()
        val placeholders = setOf("https://", "https://linkedin.com/in/", "https://github.com/")
        if (t.isEmpty() || t in placeholders || normalizedUrl(t) != null) return null
        return "Enter a web address, like linkedin.com/in/yourname."
    }
}
