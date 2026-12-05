import Dependencies
import Foundation
import Observation

@Observable
final class SignUpViewModel {
    enum Action {
        case onDisappear
        case emailChanged(String)
        case codeChanged(String)
        case sendButtonTapped
        case resendButtonTapped
        case verifyButtonTapped
        case startOverButtonTapped
        case createPasskeyButtonTapped
    }

    enum Step {
        case email
        case verify
        case createPasskey
    }

    /// 別の端末でリンクを開いた場合に備えて、確認状態を取り直す間隔
    private static let pollingInterval: Duration = .seconds(3)

    private(set) var step = Step.email
    private(set) var email = ""
    private(set) var code = ""
    private(set) var flowExpiresAt: Date?
    private(set) var isWorking = false
    private(set) var errorMessage: String?

    @ObservationIgnored
    @Dependency(\.startEmailVerificationUseCase) private var startEmailVerificationUseCase
    @ObservationIgnored
    @Dependency(\.verifySignUpEmailUseCase) private var verifySignUpEmailUseCase
    @ObservationIgnored
    @Dependency(\.fetchEmailVerificationStatusUseCase)
    private var fetchEmailVerificationStatusUseCase
    @ObservationIgnored
    @Dependency(\.discardEmailVerificationUseCase) private var discardEmailVerificationUseCase
    @ObservationIgnored
    @Dependency(\.createAccountUseCase) private var createAccountUseCase
    @ObservationIgnored
    @Dependency(\.continuousClock) private var clock
    @ObservationIgnored
    private var flow: EmailVerificationFlow?
    @ObservationIgnored
    private var pollingTask: Task<Void, Never>?
    @ObservationIgnored
    private let onSignedIn: () -> Void

    init(onSignedIn: @escaping () -> Void) {
        self.onSignedIn = onSignedIn
    }

    func send(_ action: Action) {
        switch action {
        case .onDisappear:
            pollingTask?.cancel()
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
            pollingTask?.cancel()
            flow = nil
            flowExpiresAt = nil
            code = ""
            errorMessage = nil
            step = .email
        case .createPasskeyButtonTapped:
            Task { await createAccount() }
        }
    }

    private func startEmailVerification() async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let flow = try await startEmailVerificationUseCase.execute(email, .signup)
            self.flow = flow
            flowExpiresAt = flow.expiresAt
            code = ""
            step = .verify
            startPolling()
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
            try await verifySignUpEmailUseCase.execute(flow, code)
            moveToCreatePasskey()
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

    private func startPolling() {
        pollingTask?.cancel()
        pollingTask = Task {
            while step == .verify, !Task.isCancelled {
                try? await clock.sleep(for: Self.pollingInterval)
                guard step == .verify, !Task.isCancelled, let flow else { return }
                guard let status = try? await fetchEmailVerificationStatusUseCase.execute(flow)
                else { continue }
                switch status {
                case .verified:
                    moveToCreatePasskey()
                case .expired, .consumed:
                    errorMessage = "時間切れです。コードを再送するか、最初からやり直してください。"
                case .pending:
                    break
                }
            }
        }
    }

    private func moveToCreatePasskey() {
        pollingTask?.cancel()
        step = .createPasskey
    }

    private func createAccount() async {
        guard let flow else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await createAccountUseCase.execute(flow)
            onSignedIn()
        } catch {
            presentCreationError(error)
        }
    }

    private func presentCreationError(_ error: any Error) {
        if case PasskeyAuthorizationError.cancelled = error { return }
        switch (error as? APIError)?.errorCode {
        case "credential_exists":
            errorMessage = "このパスキーは登録済みです。このパスキーでサインインできます。"
        case "email_taken":
            errorMessage = "このメールアドレスのアカウントは既にあります。サインインまたはアカウント回復をしてください。"
        case "invalid_challenge", "flow_expired":
            errorMessage = "時間切れです。もう一度お試しください。"
        default:
            errorMessage = "パスキーを作成できませんでした。もう一度お試しください。サインアップにはパスキーが必要です。"
        }
    }
}
