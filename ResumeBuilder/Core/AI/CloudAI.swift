import Foundation
import Security

/// How the app picks between Apple's on-device model and a free cloud model.
enum AIMode: String, CaseIterable, Identifiable {
    /// On-device when the phone supports it, otherwise the cloud model (if a key is set).
    case auto
    /// Never send text off the phone.
    case onDeviceOnly
    /// Always use the cloud model.
    case cloudOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "Automatic"
        case .onDeviceOnly: return "On-device only"
        case .cloudOnly: return "Cloud only"
        }
    }

    var detail: String {
        switch self {
        case .auto: return "Uses Apple's on-device model when your phone supports it. Falls back to the cloud model when it doesn't."
        case .onDeviceOnly: return "Nothing leaves your phone. Needs a device with Apple Intelligence."
        case .cloudOnly: return "Always uses the cloud model with your own key."
        }
    }
}

/// Free-tier providers that speak the OpenAI chat format. The user brings their own key, so the app
/// ships with no secrets and has no server cost.
enum CloudProvider: String, CaseIterable, Identifiable {
    /// The app's own free AI, served by the small proxy in `backend/`. No key needed.
    case hosted
    case gemini, groq, openRouter

    var id: String { rawValue }

    /// Providers the user can pick. "Hosted" only appears when a proxy URL is configured.
    static var selectable: [CloudProvider] {
        allCases.filter { $0 != .hosted || HostedAI.isConfigured }
    }

    var usesKey: Bool { self != .hosted }

    var title: String {
        switch self {
        case .hosted: return "Resume Builder free AI"
        case .gemini: return "Google Gemini"
        case .groq: return "Groq"
        case .openRouter: return "OpenRouter"
        }
    }

    var endpoint: URL {
        switch self {
        case .hosted: return HostedAI.baseURL ?? URL(string: "https://invalid.example")! // Not used: hosted has its own client.
        case .gemini: return URL(string: "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions")!
        case .groq: return URL(string: "https://api.groq.com/openai/v1/chat/completions")!
        case .openRouter: return URL(string: "https://openrouter.ai/api/v1/chat/completions")!
        }
    }

    /// Model names change over time. The user can edit this in settings.
    var defaultModel: String {
        switch self {
        case .hosted: return ""
        case .gemini: return "gemini-3.5-flash-lite"
        case .groq: return "llama-3.3-70b-versatile"
        case .openRouter: return "meta-llama/llama-3.3-70b-instruct:free"
        }
    }

    var keyPage: URL {
        switch self {
        case .hosted: return URL(string: "https://invalid.example")! // Not used: hosted needs no key.
        case .gemini: return URL(string: "https://aistudio.google.com/apikey")!
        case .groq: return URL(string: "https://console.groq.com/keys")!
        case .openRouter: return URL(string: "https://openrouter.ai/keys")!
        }
    }
}

/// Saved choices. Non-secret values live in UserDefaults; keys live in the Keychain.
enum AISettings {
    private static let defaults = UserDefaults.standard

    static var mode: AIMode {
        get { AIMode(rawValue: defaults.string(forKey: "ai.mode") ?? "") ?? .auto }
        set { defaults.set(newValue.rawValue, forKey: "ai.mode") }
    }

    static var provider: CloudProvider {
        get {
            if let saved = CloudProvider(rawValue: defaults.string(forKey: "ai.provider") ?? ""),
               CloudProvider.selectable.contains(saved) { return saved }
            return HostedAI.isConfigured ? .hosted : .gemini
        }
        set { defaults.set(newValue.rawValue, forKey: "ai.provider") }
    }

    static func model(for provider: CloudProvider) -> String {
        let saved = defaults.string(forKey: "ai.model.\(provider.rawValue)") ?? ""
        return saved.isEmpty ? provider.defaultModel : saved
    }

    static func setModel(_ model: String, for provider: CloudProvider) {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.set(trimmed == provider.defaultModel ? "" : trimmed, forKey: "ai.model.\(provider.rawValue)")
    }
}

/// Minimal Keychain wrapper for API keys.
enum KeychainStore {
    private static let service = "ResumeBuilder.ai"

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func read(_ account: String) -> String? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ value: String, account: String) {
        SecItemDelete(query(account) as CFDictionary)
        guard !value.isEmpty, let data = value.data(using: .utf8) else { return }
        var q = query(account)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// Client for the app's own proxy (see `backend/`). The proxy holds the provider key and limits use,
/// so the phone only keeps an anonymous device token.
enum HostedAI {
    private static let tokenAccount = "hosted.token"
    private static let deviceAccount = "hosted.deviceId"

    /// The proxy address. Set `AI_PROXY_URL` at build time, or paste one in AI settings.
    static var baseURL: URL? {
        let override = UserDefaults.standard.string(forKey: "ai.proxyURL") ?? ""
        let built = Bundle.main.object(forInfoDictionaryKey: "AIProxyURL") as? String ?? ""
        let raw = (override.isEmpty ? built : override).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, let url = URL(string: raw), url.scheme == "https" else { return nil }
        return url
    }

    static var isConfigured: Bool { baseURL != nil }

    private static var deviceID: String {
        if let id = KeychainStore.read(deviceAccount) { return id }
        let id = UUID().uuidString
        KeychainStore.write(id, account: deviceAccount)
        return id
    }

    private static func send(_ path: String, body: [String: Any]? = nil, token: String?) async throws -> (Data, Int) {
        guard let base = baseURL else { throw CloudAI.CloudError.noKey }
        var request = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: 40)
        request.httpMethod = body == nil ? "GET" : "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch {
            throw CloudAI.CloudError.network(error.localizedDescription)
        }
    }

    private static func register() async throws -> String {
        let (data, status) = try await send("v1/register", body: ["deviceId": deviceID], token: nil)
        guard status == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = json["token"] as? String else {
            if status == 429 { throw CloudAI.CloudError.rateLimited }
            throw CloudAI.CloudError.server(status, CloudAI.errorMessage(from: data))
        }
        KeychainStore.write(token, account: tokenAccount)
        return token
    }

    static func respond(instructions: String, prompt: String) async throws -> String {
        var token = await AccountStore.shared.accessToken() ?? KeychainStore.read(tokenAccount)
        if token == nil { token = try await register() }

        let body: [String: Any] = ["instructions": instructions, "prompt": prompt]
        var (data, status) = try await send("v1/chat", body: body, token: token)

        if status == 401 {
            // Token expired or the server secret changed: register again once.
            token = try await register()
            (data, status) = try await send("v1/chat", body: body, token: token)
        }

        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        // Every answer and every limit error carries the latest usage numbers.
        if let usage = ServerUsage(json: json?["usage"] as? [String: Any]) { AIUsage.recordServer(usage) }

        switch status {
        case 200:
            if let text = json?["text"] as? String, !text.isEmpty { return text }
            throw CloudAI.CloudError.empty
        case 429:
            let message = CloudAI.errorMessage(from: data)
            throw CloudAI.CloudError.limit(message.isEmpty ? "Limit reached. Try again later." : message)
        default:
            throw CloudAI.CloudError.server(status, CloudAI.errorMessage(from: data))
        }
    }

    /// Asks the server how much free AI is left today. Doesn't use any of it.
    @discardableResult
    static func refreshUsage() async -> ServerUsage? {
        guard isConfigured else { return nil }
        do {
            var token = await AccountStore.shared.accessToken() ?? KeychainStore.read(tokenAccount)
            if token == nil { token = try await register() }
            var (data, status) = try await send("v1/usage", token: token)
            if status == 401 {
                token = try await register()
                (data, status) = try await send("v1/usage", token: token)
            }
            guard status == 200,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let usage = ServerUsage(json: json["usage"] as? [String: Any]) else { return nil }
            AIUsage.recordServer(usage)
            return usage
        } catch {
            return nil
        }
    }
}

/// Calls a free cloud model. Only used when the user turned it on by saving their own key.
enum CloudAI {
    enum CloudError: LocalizedError {
        case noKey
        case badKey
        case rateLimited
        case network(String)
        case server(Int, String)
        /// A usage limit, with a message that is already written for the user.
        case limit(String)
        case empty

        var errorDescription: String? {
            switch self {
            case .noKey: return "Add a free API key in AI settings to use cloud AI."
            case .badKey: return "The provider rejected your API key. Check it in AI settings."
            case .rateLimited: return "You've hit the free limit for now. Wait a minute and try again."
            case .network(let m): return "Couldn't reach the AI service. \(m)"
            case .limit(let message): return message
            case .server(let code, let m): return "The AI service returned an error (\(code)). \(m)"
            case .empty: return "The AI service sent back an empty answer. Try again."
            }
        }
    }

    private static func account(_ provider: CloudProvider) -> String { "key.\(provider.rawValue)" }

    static func key(for provider: CloudProvider) -> String {
        KeychainStore.read(account(provider)) ?? ""
    }

    static func setKey(_ key: String, for provider: CloudProvider) {
        KeychainStore.write(key.trimmingCharacters(in: .whitespacesAndNewlines), account: account(provider))
    }

    /// True when a key is saved for the chosen provider.
    static var isConfigured: Bool {
        let provider = AISettings.provider
        return provider.usesKey ? !key(for: provider).isEmpty : HostedAI.isConfigured
    }

    static func respond(instructions: String, prompt: String) async throws -> String {
        let provider = AISettings.provider
        if provider == .hosted { return try await HostedAI.respond(instructions: instructions, prompt: prompt) }
        let apiKey = key(for: provider)
        guard !apiKey.isEmpty else { throw CloudError.noKey }

        var request = URLRequest(url: provider.endpoint, timeoutInterval: 40)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "model": AISettings.model(for: provider),
            "messages": [
                ["role": "system", "content": instructions],
                ["role": "user", "content": prompt]
            ],
            "temperature": 0.4,
            "max_tokens": 700
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw CloudError.network(error.localizedDescription)
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            switch status {
            case 401, 403: throw CloudError.badKey
            case 429: throw CloudError.rateLimited
            default:
                throw CloudError.server(status, errorMessage(from: data))
            }
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { throw CloudError.empty }
        return content
    }

    fileprivate static func errorMessage(from data: Data) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let err = json["error"] as? [String: Any], let m = err["message"] as? String { return String(m.prefix(200)) }
            if let m = json["error"] as? String { return String(m.prefix(200)) }
        }
        return ""
    }
}
