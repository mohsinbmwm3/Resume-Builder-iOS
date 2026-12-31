import Aether
import Foundation

/// The signed in account: tokens in the Keychain, refresh when needed, and the calls to our backend.
/// Signing in is optional. Without it the app works fully on this device.
@MainActor
final class AccountStore: ObservableObject {
    static let shared = AccountStore()

    struct User: Codable, Equatable {
        let id: String
        let email: String
        let name: String

        var displayName: String { name.isEmpty ? (email.isEmpty ? "Your account" : email) : name }
        var initials: String {
            let parts = displayName.split(separator: " ").prefix(2).compactMap(\.first)
            return String(parts).uppercased()
        }
    }

    struct Usage: Equatable {
        let used: Int
        let limit: Int
        let lifetime: Int
    }

    @Published private(set) var user: User?
    @Published private(set) var usage: Usage?
    @Published private(set) var isWorking = false
    @Published var errorMessage: String?

    var isSignedIn: Bool { user != nil }
    var canSignIn: Bool { HostedAI.isConfigured && GoogleSignIn.isConfigured }

    private enum Key {
        static let access = "account.access"
        static let refresh = "account.refresh"
        static let expiry = "account.expiry"
        static let user = "account.user"
    }

    private var refreshTask: Task<Bool, Never>?

    private init() {
        if let json = KeychainStore.read(Key.user), let data = json.data(using: .utf8),
           let saved = try? JSONDecoder().decode(User.self, from: data),
           KeychainStore.read(Key.refresh) != nil {
            user = saved
        }
    }

    // MARK: Sign in and out

    func signInWithGoogle() async {
        guard !isWorking else { return }
        errorMessage = nil
        isWorking = true
        defer { isWorking = false }
        do {
            let google = try await GoogleSignIn.signIn()
            let (data, status) = try await send("POST", "v1/auth/google",
                                                body: ["idToken": google.idToken, "nonce": google.nonce], token: nil)
            guard status == 200, let session = Session(data: data) else {
                throw AccountError.message(Self.serverMessage(data, status))
            }
            store(session)
            await refreshProfile()
        } catch GoogleSignIn.Failure.cancelled {
            // The person closed the sheet. Nothing to report.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() async {
        if let refresh = KeychainStore.read(Key.refresh) {
            _ = try? await send("POST", "v1/auth/logout", body: ["refreshToken": refresh], token: nil)
        }
        clearLocal()
    }

    /// Deletes the account and everything stored for it on our server. Data on this device stays.
    func deleteAccount() async -> Bool {
        isWorking = true
        defer { isWorking = false }
        do {
            let (data, status) = try await authorized("DELETE", "v1/account")
            guard status == 200 else { throw AccountError.message(Self.serverMessage(data, status)) }
            if let id = user?.id { SyncEngine.shared.forget(userID: id) }
            clearLocal()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func refreshProfile() async {
        guard isSignedIn else { return }
        guard let (data, status) = try? await authorized("GET", "v1/me"), status == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let u = json["usage"] as? [String: Any] else { return }
        usage = Usage(used: u["used"] as? Int ?? 0, limit: u["limit"] as? Int ?? 0, lifetime: u["lifetime"] as? Int ?? 0)
    }

    // MARK: Tokens

    /// A token that is valid now, refreshed first if it's about to expire. Nil when signed out.
    func accessToken() async -> String? {
        guard isSignedIn else { return nil }
        let expiry = Double(KeychainStore.read(Key.expiry) ?? "") ?? 0
        if let token = KeychainStore.read(Key.access), expiry - 60 > Date().timeIntervalSince1970 { return token }
        return await refresh() ? KeychainStore.read(Key.access) : nil
    }

    /// One refresh at a time, even if several requests notice the expiry together.
    private func refresh() async -> Bool {
        if let refreshTask { return await refreshTask.value }
        let task = Task<Bool, Never> { [weak self] in
            guard let self else { return false }
            return await self.performRefresh()
        }
        refreshTask = task
        let ok = await task.value
        refreshTask = nil
        return ok
    }

    private func performRefresh() async -> Bool {
        guard let refresh = KeychainStore.read(Key.refresh) else { return false }
        do {
            let (data, status) = try await send("POST", "v1/auth/refresh", body: ["refreshToken": refresh], token: nil)
            if status == 200, let session = Session(data: data) { store(session); return true }
            // The server rejected it (revoked, expired or account deleted): sign out here too.
            if status == 401 { clearLocal() }
        } catch {
            // Offline: keep the session and try again later.
        }
        return false
    }

    /// An authorized call. If the server says the token is stale, Aether renews it once and retries.
    func authorized(_ method: String, _ path: String, body: [String: Any]? = nil) async throws -> (Data, Int) {
        guard let token = await accessToken() else {
            // Still signed in means the refresh couldn't reach the server, not that the session ended.
            throw isSignedIn ? AccountError.message("Couldn't reach the server. Check your connection.") : AccountError.signedOut
        }
        return try await send(method, path, body: body, token: token)
    }

    // MARK: Plumbing

    enum AccountError: LocalizedError {
        case signedOut
        case message(String)
        var errorDescription: String? {
            switch self {
            case .signedOut: return "You're signed out."
            case .message(let text): return text
            }
        }
    }

    private struct Session {
        let access: String
        let refresh: String
        let expiresIn: Double
        let user: User

        init?(data: Data) {
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let access = json["accessToken"] as? String,
                  let refresh = json["refreshToken"] as? String,
                  let u = json["user"] as? [String: Any],
                  let id = u["id"] as? String else { return nil }
            self.access = access
            self.refresh = refresh
            self.expiresIn = json["expiresIn"] as? Double ?? 3600
            self.user = User(id: id, email: u["email"] as? String ?? "", name: u["name"] as? String ?? "")
        }
    }

    private func store(_ session: Session) {
        KeychainStore.write(session.access, account: Key.access)
        KeychainStore.write(session.refresh, account: Key.refresh)
        KeychainStore.write(String(Date().timeIntervalSince1970 + session.expiresIn), account: Key.expiry)
        if let data = try? JSONEncoder().encode(session.user), let json = String(data: data, encoding: .utf8) {
            KeychainStore.write(json, account: Key.user)
        }
        user = session.user
    }

    private func clearLocal() {
        for key in [Key.access, Key.refresh, Key.expiry, Key.user] { KeychainStore.write("", account: key) }
        user = nil
        usage = nil
    }

    /// One call to our backend. `token` is only used to tell the anonymous calls (sign in, refresh, sign out)
    /// from the signed-in ones, which carry the access token and renew it once if the server rejects it.
    private func send(_ method: String, _ path: String, body: [String: Any]? = nil, token: String?) async throws -> (Data, Int) {
        guard let client = AppNetwork.server(authorizing: token == nil ? nil : TokenBridge(store: self)) else {
            throw AccountError.message("The server address isn't set in this build.")
        }
        let endpoint = Endpoint(path: path,
                                method: HTTPMethod(rawValue: method) ?? .get,
                                body: body.map { RequestBody.jsonObject($0) })
        do {
            let response = try await client.send(endpoint)
            return (response.data, response.statusCode)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw AccountError.message(AppNetwork.connectionMessage(for: error))
        }
    }

    /// Lets Aether's `AuthInterceptor` read and renew the account's token.
    private struct TokenBridge: AuthTokenProvider {
        let store: AccountStore

        func currentToken() async -> String? { await store.accessToken() }
        func refreshToken(after rejectedToken: String?) async -> Bool { await store.renewToken(after: rejectedToken) }
    }

    /// Called after the server rejected `rejected`. If another request already renewed the token, that is enough.
    fileprivate func renewToken(after rejected: String?) async -> Bool {
        if isSignedIn, let current = KeychainStore.read(Key.access), current != rejected { return true }
        return await refresh()
    }

    private static func serverMessage(_ data: Data, _ status: Int) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let text = json["error"] as? String, !text.isEmpty { return text }
        return "Something went wrong (\(status)). Please try again."
    }
}
