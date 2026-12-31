import Aether
import Foundation

/// Every network call in the app goes through an Aether client built here, so timeouts, retries and logging
/// are decided in one place. Aether lives in `Packages/Aether` (see SETUP.md).
enum AppNetwork {
    /// Client for our own backend (accounts, sync, the free AI). Nil when no server address is configured.
    /// - Parameter provider: When given, requests carry the account's access token and a rejected token is renewed once.
    static func server(authorizing provider: AuthTokenProvider? = nil) -> APIClient? {
        guard let base = HostedAI.baseURL else { return nil }
        var interceptors: [RequestInterceptor] = []
        if let provider { interceptors.append(AuthInterceptor(provider: provider)) }
        // Repeats reads that failed for a passing reason. POSTs are never repeated, so nothing is counted twice.
        interceptors.append(RetryInterceptor(policy: .exponential(maxRetries: 2, base: 0.5)))
        #if DEBUG
        interceptors.append(LoggingInterceptor())   // Method and path only. Never headers, bodies or query strings.
        #endif
        return APIClient(baseURL: base, interceptors: interceptors, timeout: 30)
    }

    /// Client for other people's servers, called with absolute addresses (the user's own AI key, Google's token endpoint).
    /// No retries: these calls carry one-time codes or cost the user quota.
    static let external = APIClient(timeout: 40)

    /// Turns a failure to get an answer into a sentence for the person using the app.
    static func connectionMessage(for error: Error) -> String {
        if let failure = error as? NetworkError, case .transport(let urlError) = failure {
            return "Couldn't reach the server (\(urlError.code.rawValue)). Check your connection."
        }
        return "Couldn't reach the server. Check your connection."
    }
}
