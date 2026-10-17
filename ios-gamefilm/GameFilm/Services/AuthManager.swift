import AuthenticationServices
import CryptoKit
import SwiftUI

/// Rork Auth (Google / Apple) session holder. Tokens live in the Keychain.
@Observable
final class AuthManager {
    nonisolated static let shared = AuthManager()

    var user: User?
    var isLoading = true
    var isSigningIn = false
    var showError = false
    var errorMessage = ""

    private let authURL = Config.EXPO_PUBLIC_RORK_AUTH_URL
    private let appKey = Config.EXPO_PUBLIC_RORK_APP_KEY
    private let projectID = Config.EXPO_PUBLIC_PROJECT_ID
    private var codeVerifier: String?
    private var webAuthSession: ASWebAuthenticationSession?

    private var developerHint: String? {
        UserDefaults.standard.string(forKey: "RORK_DEVELOPER_HINT")
    }

    nonisolated struct User: Codable, Sendable, Equatable {
        let id: String
        let email: String
        let name: String?
        let picture: String?

        var displayName: String {
            if let name, !name.isEmpty { return name }
            if let handle = email.split(separator: "@").first, !handle.isEmpty { return String(handle) }
            return "Player"
        }

        var initials: String {
            let parts = displayName.split(separator: " ").prefix(2)
            let letters = parts.compactMap { $0.first }.map(String.init).joined()
            return letters.isEmpty ? "P" : letters.uppercased()
        }
    }

    nonisolated private init() {
        Task { @MainActor in await checkAuth() }
    }

    /// Synchronous Keychain read used by the Supabase client.
    nonisolated func getAccessToken() -> String? {
        KeychainHelper.get("access_token")
    }

    // MARK: PKCE

    private func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64URL
    }

    private func generateCodeChallenge(from verifier: String) -> String {
        Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
    }

    private var authEnv: String {
        #if targetEnvironment(simulator)
        return "simulator"
        #else
        return "native"
        #endif
    }

    private func userFromToken(_ token: String) -> User? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var base64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64.append("=") }
        guard let data = Data(base64Encoded: base64),
              let payload = try? JSONDecoder().decode(JWTPayload.self, from: data) else { return nil }
        if let exp = payload.exp, Date(timeIntervalSince1970: exp) < Date() { return nil }
        return User(id: payload.sub, email: payload.email ?? "", name: payload.name, picture: payload.picture)
    }

    private func getRefreshToken() -> String? {
        #if targetEnvironment(simulator)
        if let injected = UserDefaults.standard.string(forKey: "RORK_AUTH_REFRESH_TOKEN") { return injected }
        #endif
        return KeychainHelper.get("refresh_token")
    }

    // MARK: Session

    func checkAuth() async {
        defer { isLoading = false }
        if let token = KeychainHelper.get("access_token"), let user = userFromToken(token) {
            self.user = user
            return
        }
        if getRefreshToken() != nil {
            await refreshToken()
        }
    }

    /// Refreshes the access token if it is expired. Returns true when a valid token is available.
    @discardableResult
    func ensureFreshToken() async -> Bool {
        if let token = KeychainHelper.get("access_token"), userFromToken(token) != nil { return true }
        await refreshToken()
        return user != nil
    }

    func signIn(provider: String) async {
        isSigningIn = true
        defer { isSigningIn = false }
        do {
            let verifier = generateCodeVerifier()
            codeVerifier = verifier
            guard let url = URL(string: "\(authURL)/oauth/initiate") else {
                setError("Invalid auth URL")
                return
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            var body: [String: String] = [
                "app_key": appKey,
                "provider": provider,
                "code_challenge": generateCodeChallenge(from: verifier),
                "target": "swift",
                "env": authEnv,
            ]
            if authEnv == "simulator", let hint = developerHint { body["developer_hint"] = hint }
            request.httpBody = try JSONEncoder().encode(body)

            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? -1
                if let err = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                    setError(err.error)
                } else {
                    setError("Sign in failed (\(code))")
                }
                return
            }
            let initiate = try JSONDecoder().decode(InitiateResponse.self, from: data)

            let code: String
            if initiate.flow == "popup" {
                do {
                    code = try await pollForCode(state: initiate.state)
                } catch AuthError.cancelledByUser {
                    code = try await runWebAuthSession(authURL: initiate.auth_url)
                }
            } else {
                code = try await runWebAuthSession(authURL: initiate.auth_url)
            }
            await exchangeCode(code)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return
        } catch {
            setError(error.localizedDescription)
        }
    }

    private func pollForCode(state: String) async throws -> String {
        guard let url = URL(string: "\(authURL)/oauth/poll-code") else { throw AuthError.invalidURL }
        let deadline = Date().addingTimeInterval(5 * 60)
        while Date() < deadline {
            try await Task.sleep(for: .milliseconds(1500))
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(["app_key": appKey, "state": state])
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let poll = try? JSONDecoder().decode(PollCodeResponse.self, from: data) else { continue }
            if poll.status == "cancelled" { throw AuthError.cancelledByUser }
            if poll.status == "ready", let code = poll.code { return code }
        }
        throw AuthError.popupTimeout
    }

    private func runWebAuthSession(authURL authURLString: String) async throws -> String {
        let callbackScheme = "rork-\(projectID)"
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            guard let url = URL(string: authURLString) else {
                continuation.resume(throwing: AuthError.invalidURL)
                return
            }
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { [weak self] callbackURL, error in
                Task { @MainActor in self?.webAuthSession = nil }
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let url = callbackURL,
                      let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                      let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
                    continuation.resume(throwing: AuthError.noCode)
                    return
                }
                continuation.resume(returning: code)
            }
            webAuthSession = session
            session.presentationContextProvider = WebAuthPresentationContext.shared
            session.prefersEphemeralWebBrowserSession = false
            session.start()
        }
    }

    private func exchangeCode(_ code: String) async {
        guard let verifier = codeVerifier else { return }
        codeVerifier = nil
        guard let url = URL(string: "\(authURL)/oauth/token") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(["app_key": appKey, "code": code, "code_verifier": verifier])
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                let status = (response as? HTTPURLResponse)?.statusCode ?? -1
                if let err = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                    setError(err.error)
                } else {
                    setError("Sign in failed (\(status))")
                }
                return
            }
            let token = try JSONDecoder().decode(TokenResponse.self, from: data)
            KeychainHelper.set("access_token", value: token.access_token)
            KeychainHelper.set("refresh_token", value: token.refresh_token)
            user = token.user
        } catch {
            setError("Sign in failed: \(error.localizedDescription)")
        }
    }

    private func refreshToken() async {
        guard let stored = getRefreshToken() else {
            user = nil
            return
        }
        guard let url = URL(string: "\(authURL)/oauth/refresh") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(["app_key": appKey, "refresh_token": stored])
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            guard status == 200 else {
                // Only a definitive rejection should sign the user out; network hiccups keep the session.
                if (400..<500).contains(status) { await signOut() }
                return
            }
            let refresh = try JSONDecoder().decode(RefreshResponse.self, from: data)
            KeychainHelper.set("access_token", value: refresh.access_token)
            user = userFromToken(refresh.access_token)
        } catch {
            print("Auth refresh failed: \(error.localizedDescription)")
        }
    }

    func signOut() async {
        KeychainHelper.delete("access_token")
        KeychainHelper.delete("refresh_token")
        UserDefaults.standard.removeObject(forKey: "RORK_AUTH_REFRESH_TOKEN")
        user = nil
    }

    private func setError(_ message: String) {
        errorMessage = message
        showError = true
    }
}

// MARK: - Wire types

nonisolated private struct JWTPayload: Codable, Sendable {
    let sub: String
    let email: String?
    let name: String?
    let picture: String?
    let exp: TimeInterval?
}

nonisolated private struct InitiateResponse: Codable, Sendable {
    let auth_url: String
    let state: String
    let flow: String?
}

nonisolated private struct PollCodeResponse: Codable, Sendable {
    let status: String
    let code: String?
}

nonisolated private struct TokenResponse: Codable, Sendable {
    let access_token: String
    let refresh_token: String
    let user: AuthManager.User
}

nonisolated private struct RefreshResponse: Codable, Sendable {
    let access_token: String
    let expires_in: Int
}

nonisolated private struct ErrorResponse: Codable, Sendable {
    let error: String
}

nonisolated enum AuthError: LocalizedError {
    case noCode
    case invalidURL
    case popupTimeout
    case cancelledByUser

    var errorDescription: String? {
        switch self {
        case .noCode: "No authorization code received"
        case .invalidURL: "Invalid URL"
        case .popupTimeout: "Sign-in timed out, please try again"
        case .cancelledByUser: "Sign-in cancelled"
        }
    }
}

private extension Data {
    var base64URL: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

final class WebAuthPresentationContext: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = WebAuthPresentationContext()

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }
}
