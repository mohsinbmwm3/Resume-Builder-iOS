import Foundation

/// Validation and clean-up for the contact fields. Every field is optional,
/// so an empty value is always valid; problems are advisory and never block export.
enum ContactValidation {

    // MARK: Email

    private static let emailPattern = #"^[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}$"#

    static func isValidEmail(_ value: String) -> Bool {
        let t = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count <= 254 else { return false }
        return t.range(of: emailPattern, options: .regularExpression) != nil
    }

    /// Emails never contain whitespace.
    static func sanitizeEmail(_ value: String) -> String {
        String(value.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) })
    }

    static func emailError(_ value: String) -> String? {
        let t = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || isValidEmail(t) { return nil }
        return "Enter a valid email, like name@example.com."
    }

    // MARK: Phone

    private static let phoneAllowed = Set("0123456789+-(). ")

    /// Keeps digits and common separators, allows `+` only as the first character,
    /// and caps the length.
    static func sanitizePhone(_ value: String) -> String {
        var out = ""
        for ch in value where phoneAllowed.contains(ch) {
            if ch == "+" && !out.isEmpty { continue }
            out.append(ch)
        }
        return String(out.prefix(24))
    }

    static func digitCount(_ value: String) -> Int {
        value.filter(\.isNumber).count
    }

    /// E.164 allows up to 15 digits; fewer than 7 is not a usable number.
    static func isValidPhone(_ value: String) -> Bool {
        (7...15).contains(digitCount(value))
    }

    static func phoneError(_ value: String) -> String? {
        let t = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || isValidPhone(t) { return nil }
        return digitCount(t) < 7 ? "Phone numbers need at least 7 digits." : "Phone numbers can have at most 15 digits."
    }

    // MARK: Links

    /// Returns an http(s) URL, adding `https://` when the scheme is missing.
    /// Returns nil when the text can't be a web address.
    static func normalizedURL(_ value: String) -> URL? {
        var t = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.contains(" ") else { return nil }
        if !t.contains("://") { t = "https://" + t }
        guard let url = URL(string: t),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, host.contains("."), !host.hasPrefix("."), !host.hasSuffix(".")
        else { return nil }
        return url
    }

    static func urlError(_ value: String) -> String? {
        let t = value.trimmingCharacters(in: .whitespacesAndNewlines)
        // Ignore the bare prefixes the "Add link" menu inserts.
        let placeholders: Set<String> = ["https://", "https://linkedin.com/in/", "https://github.com/"]
        if t.isEmpty || placeholders.contains(t) || normalizedURL(t) != nil { return nil }
        return "Enter a web address, like linkedin.com/in/yourname."
    }
}
