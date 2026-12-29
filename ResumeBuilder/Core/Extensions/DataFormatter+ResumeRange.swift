//
//  DataFormatter+ResumeRange.swift
//  ResumeBuilder
//
//  Created by Mohsin Khan on 09/11/25.
//
import Foundation

/// Formats resume date ranges. An item with a start date and no end date reads as "Present".
enum ResumeDateFormatter {
    private static let monthYear: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM yyyy"
        return f
    }()

    static func month(_ date: Date) -> String { monthYear.string(from: date) }

    /// Examples: "Jan 2022–Present", "Aug 2010–May 2014", "May 2014", nil.
    static func range(start: Date?, end: Date?) -> String? {
        switch (start, end) {
        case let (s?, e?): return "\(month(s))–\(month(e))"
        case let (s?, nil): return "\(month(s))–Present"
        case let (nil, e?): return month(e)
        case (nil, nil): return nil
        }
    }
}

extension DateFormatter {
    /// Kept for source compatibility. Prefer `ResumeDateFormatter.range(start:end:)`.
    static func resumeRange(_ s: Date, _ e: Date) -> String {
        ResumeDateFormatter.range(start: s, end: e) ?? ""
    }
}
