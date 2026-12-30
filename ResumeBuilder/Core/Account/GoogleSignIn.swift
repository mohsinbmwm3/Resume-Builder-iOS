import AuthenticationServices
import CryptoKit
import UIKit

/// Sign in with Google without any SDK: the standard OAuth flow with PKCE in a system web sheet.
/// The result is a Google ID token that our backend checks (`POST /v1/auth/google`).
///
/// Set `GOOGLE_CLIENT_ID` (an iOS client ID from Google Cloud) in your local build settings.
enum GoogleSignIn {
    enum Failure: LocalizedError {
        case notConfigured
        case cancelled
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .notConfigured: return "Google sign-in isn't set up in this build."
            case .cancelled: return nil
            case .failed(let message): return message
            }
        }
    }

    struct Result {
        let idToken: String
        let nonce: String
    }

    static var clientID: String {
        (Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static var isConfigured: Bool { clientID.hasSuffix(".apps.googleusercontent.com") && !clientID.hasPrefix("$(") }

    /// Google's iOS redirect scheme is the client ID written backwards.
    private static var redirectScheme: String {
        "com.googleusercontent.apps." + clientID.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
    }
    private static var redirectURI: String { "\(redirectScheme):/oauth2redirect" }

    private static var activeSession: ASWebAuthenticationSession?
    private static let presenter = Presenter()

    @MainActor
    static func signIn() async throws -> Result {
        guard isConfigured else { throw Failure.notConfigured }

        let verifier = random(64)
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
        let state = random(24)
        let nonce = random(24)

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "nonce", value: nonce)
        ]

        let callback = try await openWebSheet(components.url!)
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

        if let error = value("error") {
            if error == "access_denied" { throw Failure.cancelled }
            throw Failure.failed("Google said: \(error).")
        }
        guard value("state") == state, let code = value("code") else {
            throw Failure.failed("The sign-in response didn't match. Please try again.")
        }
        let idToken = try await exchange(code: code, verifier: verifier)
        return Result(idToken: idToken, nonce: nonce)
    }

    @MainActor
    private static func openWebSheet(_ url: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: redirectScheme) { callback, error in
                activeSession = nil
                if let callback {
                    continuation.resume(returning: callback)
                } else if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    continuation.resume(throwing: Failure.cancelled)
                } else {
                    continuation.resume(throwing: Failure.failed(error?.localizedDescription ?? "Sign-in failed."))
                }
            }
            session.presentationContextProvider = presenter
            session.prefersEphemeralWebBrowserSession = false
            activeSession = session
            if !session.start() {
                activeSession = nil
                continuation.resume(throwing: Failure.failed("Couldn't open the sign-in sheet."))
            }
        }
    }

    private static func exchange(code: String, verifier: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "code_verifier", value: verifier),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "grant_type", value: "authorization_code")
        ]
        request.httpBody = form.percentEncodedQuery?.data(using: .utf8)

        let data: Data
        let response: URLResponse
        do { (data, response) = try await URLSession.shared.data(for: request) }
        catch { throw Failure.failed("Couldn't reach Google. Check your connection.") }

        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard (response as? HTTPURLResponse)?.statusCode == 200, let idToken = json?["id_token"] as? String else {
            throw Failure.failed((json?["error_description"] as? String) ?? "Google didn't finish the sign-in.")
        }
        return idToken
    }

    private static func random(_ bytes: Int) -> String {
        var data = Data(count: bytes)
        let status = data.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, bytes, $0.baseAddress!) }
        if status != errSecSuccess { return UUID().uuidString + UUID().uuidString }
        return data.base64URL
    }

    private final class Presenter: NSObject, ASWebAuthenticationPresentationContextProviding {
        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? ASPresentationAnchor()
        }
    }
}

private extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
