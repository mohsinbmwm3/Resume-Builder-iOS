import Foundation
import UIKit

/// Facts about this build, read from the app's Info.plist. The App Store ID and feedback email are
/// build settings (`APP_STORE_ID`, `FEEDBACK_EMAIL` in project.yml) so they aren't hard-coded.
enum AppInfo {
    private static func plist(_ key: String) -> String {
        (Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static var version: String { plist("CFBundleShortVersionString") }
    static var build: String { plist("CFBundleVersion") }
    static var feedbackEmail: String { plist("FeedbackEmail") }
    static var appStoreID: String { plist("AppStoreID") }

    /// Opens the review box on the App Store page. Only known once the app has an App Store ID.
    static var writeReviewURL: URL? {
        guard !appStoreID.isEmpty, appStoreID.allSatisfy(\.isNumber) else { return nil }
        return URL(string: "https://apps.apple.com/app/id\(appStoreID)?action=write-review")
    }

    /// Short, non-identifying description added to feedback so problems are easier to reproduce.
    static var deviceSummary: String {
        "Resume Builder \(version) (\(build)), \(UIDevice.current.model), iOS \(UIDevice.current.systemVersion)"
    }

    /// A ready-to-send email. The person sees and can edit everything before sending.
    static func feedbackMailURL(kind: String, message: String) -> URL? {
        guard !feedbackEmail.isEmpty else { return nil }
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = feedbackEmail
        parts.queryItems = [
            URLQueryItem(name: "subject", value: "Resume Builder feedback: \(kind)"),
            URLQueryItem(name: "body", value: "\(message)\n\n---\n\(deviceSummary)")
        ]
        return parts.url
    }
}

/// Decides when to ask for an App Store rating. Rules, so it never nags:
/// the tour is done, the person has had a few good moments (exports or accepted AI suggestions),
/// it has been a couple of days, and we haven't asked in the last 90 days (at most 3 times ever).
enum ReviewPrompter {
    static let momentsNeeded = 3
    static let minDaysSinceFirstLaunch = 2
    static let daysBetweenAsks = 90
    static let maxAsks = 3

    private enum Key {
        static let firstLaunch = "review.firstLaunch"
        static let moments = "review.moments"
        static let lastAsked = "review.lastAsked"
        static let askCount = "review.askCount"
        static let tourDone = "onboarding.completed"
    }

    static func registerLaunch(defaults: UserDefaults = .standard, now: Date = Date()) {
        if defaults.object(forKey: Key.firstLaunch) == nil { defaults.set(now, forKey: Key.firstLaunch) }
    }

    /// Call after something the person would be pleased with: a PDF exported, an AI suggestion kept.
    static func recordHappyMoment(defaults: UserDefaults = .standard) {
        defaults.set(defaults.integer(forKey: Key.moments) + 1, forKey: Key.moments)
    }

    static func shouldAsk(defaults: UserDefaults = .standard, now: Date = Date()) -> Bool {
        guard defaults.bool(forKey: Key.tourDone) else { return false }
        guard defaults.integer(forKey: Key.moments) >= momentsNeeded else { return false }
        guard defaults.integer(forKey: Key.askCount) < maxAsks else { return false }

        guard let first = defaults.object(forKey: Key.firstLaunch) as? Date,
              now.timeIntervalSince(first) >= Double(minDaysSinceFirstLaunch) * 86_400 else { return false }

        if let last = defaults.object(forKey: Key.lastAsked) as? Date,
           now.timeIntervalSince(last) < Double(daysBetweenAsks) * 86_400 { return false }
        return true
    }

    /// Call whenever the prompt was shown, whatever the answer, so it waits before returning.
    static func markAsked(defaults: UserDefaults = .standard, now: Date = Date()) {
        defaults.set(now, forKey: Key.lastAsked)
        defaults.set(defaults.integer(forKey: Key.askCount) + 1, forKey: Key.askCount)
    }
}
