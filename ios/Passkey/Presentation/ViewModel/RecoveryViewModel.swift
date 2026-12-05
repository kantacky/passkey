import Dependencies
import Foundation
import Observation

@Observable
final class RecoveryViewModel {
    enum Action {
        case emailChanged(String)
        case codeChanged(String)
        case sendButtonTapped
        case resendButtonTapped
        case verifyButtonTapped
        case startOverButtonTapped
    }

    enum Step {
        case email
        case verify
    }

    private(set) var step = Step.email
    private(set) var email = ""
    private(set) var code = ""
    private(set) var flowExpiresAt: Date?
    private(set) var isWorking = false
    private(set) var errorMessage: String?

    @ObservationIgnored
    @Dependency(\.startEmailVerificationUseCase) private var startEmailVerificationUseCase
    @ObservationIgnored
    @Dependency(\.verifyRecoveryEmailUseCase) private var verifyRecoveryEmailUseCase
    @ObservationIgnored
    @Dependency(\.discardEmailVerificationUseCase) private var discardEmailVerificationUseCase
    @ObservationIgnored
    private var flow: EmailVerificationFlow?
    @ObservationIgnored
    private let onSignedIn: () -> Void

    init(onSignedIn: @escaping () -> Void) {
        self.onSignedIn = onSignedIn
    }

    func send(_ action: Action) {
        switch action {
        case .emailChanged(let email):
            self.email = email
        case .codeChanged(let code):
            self.code = code
        case .sendButtonTapped, .resendButtonTapped:
            Task { await startEmailVerification() }
        case .verifyButtonTapped:
            Task { await verify() }
        case .startOverButtonTapped:
            try? discardEmailVerificationUseCase.execute()
            flow = nil
            flowExpiresAt = nil
            code = ""
            errorMessage = nil
            step = .email
        }
    }

    private func startEmailVerification() async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let flow = try await startEmailVerificationUseCase.execute(email, .recovery)
            self.flow = flow
            flowExpiresAt = flow.expiresAt
            code = ""
            step = .verify
        } catch {
            errorMessage = "確認メールを送信できませんでした。メールアドレスを確認して、もう一度お試しください。"
        }
    }

    private func verify() async {
        guard let flow else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await verifyRecoveryEmailUseCase.execute(flow, code)
            onSignedIn()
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
        } catch {
            errorMessage = "コードを確認できませんでした。もう一度お試しください。"
        }
    }
}
