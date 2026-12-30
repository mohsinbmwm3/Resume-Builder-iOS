import Foundation

/// What a spoken description should become.
enum SpeechTarget {
    case bullets   // one or more resume bullet points
    case summary   // a short paragraph
    case title     // a job title or headline
}

/// Rule-based clean-up of a spoken transcript. Used on its own when the on-device model isn't
/// available, and as a safety net around the model's output.
enum SpeechCleanup {

    static func clean(_ transcript: String, target: SpeechTarget) -> [String] {
        var text = transcript

        // Filler words and false starts.
        let patterns = [
            #"(?i)\b(?:um+|uh+|erm|hmm+|er)\b,?"#,
            #"(?i)\byou know,?"#,
            #"(?i)\bi mean,?"#,
            #"(?i)\b(?:so|okay|ok|well),\s+"#
        ]
        for p in patterns {
            text = text.replacingOccurrences(of: p, with: " ", options: .regularExpression)
        }
        text = text.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }

        switch target {
        case .title:
            let first = text.components(separatedBy: CharacterSet(charactersIn: ".,;!?")).first ?? text
            let stripped = first
                .replacingOccurrences(of: #"(?i)^(?:i(?:['’]m| am| was)(?: a| an| the)?|my (?:job )?title is|i work as(?: a| an)?|working as(?: a| an)?)\s+"#,
                                      with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            return [titleCase(stripped)]

        case .summary:
            return [sentenceCase(dropLeadingI(text))]

        case .bullets:
            // Split on sentence ends and on "and then".
            let marked = text
                .replacingOccurrences(of: #"(?i)\band then\b"#, with: ".", options: .regularExpression)
                .replacingOccurrences(of: #"(?<=[.!?])\s+"#, with: "\n", options: .regularExpression)
            return marked
                .components(separatedBy: .newlines)
                .map { dropLeadingI($0.trimmingCharacters(in: CharacterSet(charactersIn: " .")))}
                .filter { $0.count > 2 }
                .map(sentenceCase)
        }
    }

    /// "I led a team" becomes "led a team". Resume bullets don't use "I".
    static func dropLeadingI(_ s: String) -> String {
        s
            // Leading connectors from speech: "so", "and", "also"…
            .replacingOccurrences(of: #"(?i)^(?:(?:so|and|also|then|well|okay|ok),?\s+)+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)^i(?:['’]ve| have| also| then)?\s+"#, with: "", options: .regularExpression)
    }

    static func sentenceCase(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = t.first else { return t }
        t.replaceSubrange(t.startIndex...t.startIndex, with: String(first).uppercased())
        if let last = t.last, !".!?".contains(last) { t += "." }
        return t
    }

    static func titleCase(_ s: String) -> String {
        let small: Set<String> = ["of", "and", "the", "for", "in", "at", "to", "a", "an", "or"]
        let words = s.split(separator: " ").enumerated().map { index, word -> String in
            let w = String(word)
            // Keep acronyms and mixed case such as iOS or QA as spoken.
            if w.contains(where: \.isUppercase) { return w }
            if index > 0, small.contains(w.lowercased()) { return w.lowercased() }
            return w.prefix(1).uppercased() + w.dropFirst()
        }
        return words.joined(separator: " ")
    }
}
