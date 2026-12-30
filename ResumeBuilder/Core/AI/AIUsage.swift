import Foundation

/// What the free cloud AI reports about today's use. The server enforces the limit, so its numbers win.
struct ServerUsage: Codable, Equatable {
    var used: Int
    var limit: Int
    var resetsAt: Date

    var remaining: Int { max(limit - used, 0) }
    var fractionUsed: Double { limit > 0 ? min(Double(used) / Double(limit), 1) : 0 }
    var isExhausted: Bool { limit > 0 && used >= limit }
    /// True when a quarter or less of today's free AI is left.
    var isLow: Bool { limit > 0 && !isExhausted && remaining * 4 <= limit }

    /// Reads the `usage` object the proxy sends with answers and errors.
    init?(json: [String: Any]?) {
        guard let json,
              let used = json["used"] as? Int,
              let limit = json["limit"] as? Int,
              let reset = json["resetsAt"] as? String,
              let date = ServerUsage.parseDate(reset) else { return nil }
        self.used = used
        self.limit = limit
        self.resetsAt = date
    }

    private static func parseDate(_ text: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFraction.date(from: text) { return d }
        return ISO8601DateFormatter().date(from: text)
    }
}

/// Counts how often AI is used, for the settings screen. Everything stays on this phone.
enum AIUsage {
    enum Source { case onDevice, cloud }

    private static let defaults = UserDefaults.standard
    private static let dayKey = "ai.usage.day"
    private static let onDeviceKey = "ai.usage.onDevice"
    private static let cloudKey = "ai.usage.cloud"
    private static let lifetimeKey = "ai.usage.lifetime"
    private static let serverKey = "ai.usage.server"

    private static func todayString() -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    /// Starts a new day's counters when the date changed.
    private static func rollOverIfNeeded() {
        let today = todayString()
        guard defaults.string(forKey: dayKey) != today else { return }
        defaults.set(today, forKey: dayKey)
        defaults.set(0, forKey: onDeviceKey)
        defaults.set(0, forKey: cloudKey)
    }

    static func recordUse(_ source: Source) {
        rollOverIfNeeded()
        let key = source == .onDevice ? onDeviceKey : cloudKey
        defaults.set(defaults.integer(forKey: key) + 1, forKey: key)
        defaults.set(defaults.integer(forKey: lifetimeKey) + 1, forKey: lifetimeKey)
    }

    static var todayOnDevice: Int { rollOverIfNeeded(); return defaults.integer(forKey: onDeviceKey) }
    static var todayCloud: Int { rollOverIfNeeded(); return defaults.integer(forKey: cloudKey) }
    static var lifetime: Int { defaults.integer(forKey: lifetimeKey) }

    /// The last numbers the server gave us. Dropped once its reset time has passed, because a new day
    /// means a fresh allowance.
    static var server: ServerUsage? {
        guard let data = defaults.data(forKey: serverKey),
              let saved = try? JSONDecoder().decode(ServerUsage.self, from: data) else { return nil }
        if saved.resetsAt <= Date() { return ServerUsage.fresh(limit: saved.limit) }
        return saved
    }

    static func recordServer(_ usage: ServerUsage) {
        if let data = try? JSONEncoder().encode(usage) { defaults.set(data, forKey: serverKey) }
    }
}

extension ServerUsage {
    /// A new day with nothing used yet, until the server says otherwise. The server resets at UTC midnight.
    static func fresh(limit: Int) -> ServerUsage {
        let nextMidnight = (floor(Date().timeIntervalSince1970 / 86_400) + 1) * 86_400
        return ServerUsage(used: 0, limit: limit, resetsAt: Date(timeIntervalSince1970: nextMidnight))
    }

    init(used: Int, limit: Int, resetsAt: Date) {
        self.used = used
        self.limit = limit
        self.resetsAt = resetsAt
    }
}
