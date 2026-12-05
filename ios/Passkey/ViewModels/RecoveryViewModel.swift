import AuthenticationServices
import SwiftUI

@MainActor
@Observable
final class RecoveryViewModel {
    enum Step {
        case email
        case verify
    }

    @ObservationIgnored let api: any APIClient
    @ObservationIgnored let sessionStore: any SessionStore

    var email = ""
    var code = ""
    var step = Step.email
    var errorMessage: String?
    var isWorking = false
    @ObservationIgnored private var flowID: UUID?
    @ObservationIgnored private var flowSecret: String?
    @ObservationIgnored var flowExpiresAt: Date?

    init(api: any APIClient, sessionStore: any SessionStore) {
        self.api = api
        self.sessionStore = sessionStore
    }

    func startButtonTapped() async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let response = try await api.startEmailVerification(email: email, purpose: .recovery)
            flowID = response.id
            flowSecret = response.secret
            flowExpiresAt = response.expiresAt ?? Date().addingTimeInterval(600)
            try sessionStore.saveActiveFlow(id: response.id, secret: response.secret)
            code = ""
            step = .verify
        } catch {
            errorMessage = "確認メールを送信できませんでした。メールアドレスを確認して、もう一度お試しください。"
        }
    }

    func verifyButtonTapped() async -> SessionResponse? {
        guard let flowID, let flowSecret else { return nil }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let response = try await api.verifyEmail(
                id: flowID, secret: flowSecret, request: .code(code), includeSession: false)
            try? sessionStore.deleteActiveFlow()
            return response.session
        } catch let error as APIError {
            switch error.errorCode {
            case "invalid_code":
                errorMessage = "コードが正しくありません"
            case "device_mismatch":
                errorMessage = "登録を始めた画面でコードを入力してください"
            case "flow_expired":
                errorMessage = "時間切れです。コードを再送するか、最初からやり直してください。"
            default:
                errorMessage = error.errorDescription
            }
            return nil
        } catch {
            errorMessage = "コードを確認できませんでした。もう一度お試しください。"
            return nil
        }
    }

    func startOverButtonTapped() {
        try? sessionStore.deleteActiveFlow()
        flowID = nil
        flowSecret = nil
        code = ""
        step = .email
        errorMessage = nil
    }
}
