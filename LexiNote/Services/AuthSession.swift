import Foundation
import Observation
import FirebaseAuth
import FirebaseCore
import GoogleSignIn
import UIKit

@MainActor
@Observable
final class AuthSession {
    var user: FirebaseAuth.User?
    var isLoading = true
    var errorMessage: String?

    private var authStateHandle: AuthStateDidChangeListenerHandle?

    init() {
        user = Auth.auth().currentUser
        authStateHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in
                self?.user = user
                self?.isLoading = false
            }
        }
    }

    var isSignedIn: Bool {
        user != nil
    }

    var isGoogleUser: Bool {
        user?.providerData.contains(where: { $0.providerID == "google.com" }) ?? false
    }

    var accountEmail: String {
        user?.email ?? "已登入帳號"
    }

    func canAccess(_ word: Word) -> Bool {
        word.sourceRaw == "pack" || word.ownerID == user?.uid
    }

    func canAccess(_ log: StudyLog) -> Bool {
        log.ownerID == user?.uid
    }

    func signIn(email: String, password: String) async {
        await perform {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                Auth.auth().signIn(withEmail: email, password: password) { _, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: ())
                    }
                }
            }
        }
    }

    func createAccount(email: String, password: String) async {
        await perform {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                Auth.auth().createUser(withEmail: email, password: password) { _, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: ())
                    }
                }
            }
        }
    }

    func sendPasswordReset(email: String) async {
        await perform {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                Auth.auth().sendPasswordReset(withEmail: email) { error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: ())
                    }
                }
            }
        }
    }

    func signInWithGoogle() async {
        errorMessage = nil

        guard let clientID = FirebaseApp.app()?.options.clientID else {
            errorMessage = "找不到 Google Client ID，請確認 GoogleService-Info.plist 已加入專案。"
            return
        }

        guard let presentingViewController = presentingViewController() else {
            errorMessage = "目前無法開啟 Google 登入視窗，請稍後再試。"
            return
        }

        isLoading = true
        do {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presentingViewController)

            guard let idToken = result.user.idToken?.tokenString else {
                throw AuthError.missingGoogleToken
            }

            let credential = GoogleAuthProvider.credential(
                withIDToken: idToken,
                accessToken: result.user.accessToken.tokenString
            )

            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                Auth.auth().signIn(with: credential) { _, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: ())
                    }
                }
            }
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    func signOut() {
        do {
            try Auth.auth().signOut()
            GIDSignIn.sharedInstance.signOut()
            user = nil
            UserDefaults.standard.removeObject(forKey: "activeUserID")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func handleOpenURL(_ url: URL) -> Bool {
        GIDSignIn.sharedInstance.handle(url)
    }

    private func perform(_ operation: () async throws -> Void) async {
        errorMessage = nil
        isLoading = true

        do {
            try await operation()
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = friendlyErrorMessage(for: error)
        }
    }

    private func presentingViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }

        let window = scenes
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }

        var controller = window?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }

    private func friendlyErrorMessage(for error: Error) -> String {
        let code = AuthErrorCode(rawValue: (error as NSError).code)

        switch code {
        case .wrongPassword, .invalidCredential:
            return "電子郵件或密碼不正確。"
        case .userNotFound:
            return "找不到這個帳號，請先註冊。"
        case .emailAlreadyInUse:
            return "這個電子郵件已經註冊過了，請直接登入。"
        case .weakPassword:
            return "密碼至少需要 6 個字元。"
        case .invalidEmail:
            return "請輸入有效的電子郵件。"
        case .networkError:
            return "目前無法連線，請檢查網路後再試。"
        default:
            return error.localizedDescription
        }
    }

    private enum AuthError: LocalizedError {
        case missingGoogleToken

        var errorDescription: String? {
            "Google 登入未取得有效的驗證資訊。"
        }
    }
}
