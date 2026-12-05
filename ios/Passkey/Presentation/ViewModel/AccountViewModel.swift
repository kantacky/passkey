import Dependencies
import Foundation
import Observation

@Observable
final class AccountViewModel {
    enum Action {
        case newEmailChanged(String)
        case codeChanged(String)
        case sendButtonTapped
        case changeEmailButtonTapped
        case signOutButtonTapped
        case deleteAccountButtonTapped
        case deleteConfirmed
        case deleteCancelled
    }

    enum EmailChangeStep {
        case inactive
        case verifying
        case completed
    }

    private(set) var currentEmail: String
    private(set) var newEmail = ""
    private(set) var code = ""
    private(set) var emailChangeStep = EmailChangeStep.inactive
    private(set) var showsDeleteConfirmation = false
    private(set) var isWorking = false
    private(set) var errorMessage: String?
    private(set) var noticeMessage: String?
    let reauthentication = ReauthenticationViewModel()

    @ObservationIgnored
    @Dependency(\.startEmailVerificationUseCase) private var startEmailVerificationUseCase
    @ObservationIgnored
    @Dependency(\.changeEmailUseCase) private var changeEmailUseCase
    @ObservationIgnored
    @Dependency(\.signOutUseCase) private var signOutUseCase
    @ObservationIgnored
    @Dependency(\.deleteAccountUseCase) private var deleteAccountUseCase
    @ObservationIgnored
    private let userHandle: String
    @ObservationIgnored
    private var flow: EmailVerificationFlow?
    @ObservationIgnored
    private let onSignedOut: () -> Void

    init(user: User, onSignedOut: @escaping () -> Void) {
        currentEmail = user.email
        userHandle = user.userHandle
        self.onSignedOut = onSignedOut
    }

    func send(_ action: Action) {
        switch action {
        case .newEmailChanged(let email):
            newEmail = email
        case .codeChanged(let code):
            self.code = code
        case .sendButtonTapped:
            Task { await startEmailChange() }
        case .changeEmailButtonTapped:
            Task { await changeEmail() }
        case .signOutButtonTapped:
            Task {
                try? await signOutUseCase.execute()
                onSignedOut()
            }
        case .deleteAccountButtonTapped:
            showsDeleteConfirmation = true
        case .deleteConfirmed:
            showsDeleteConfirmation = false
            Task { await deleteAccount() }
        case .deleteCancelled:
            showsDeleteConfirmation = false
        }
    }

    private func startEmailChange() async {
        await performSensitiveWork { [self] in
            flow = try await startEmailVerificationUseCase.execute(newEmail, .emailChange)
            code = ""
            emailChangeStep = .verifying
        }
    }

    private func changeEmail() async {
        guard let flow else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            currentEmail = try await changeEmailUseCase.execute(flow, code, newEmail, userHandle)
            self.flow = nil
            newEmail = ""
            code = ""
            emailChangeStep = .completed
            noticeMessage = "メールアドレスを変更しました。パスワード管理に表示されるメールアドレスは古いままの場合があります。サインインには影響しません。"
        } catch let error as APIError {
            switch error.errorCode {
            case "invalid_code":
                errorMessage = "コードが正しくありません"
            case "email_taken":
                errorMessage = "このメールアドレスは既に使われています"
            case "flow_expired":
                errorMessage = "時間切れです。最初からやり直してください。"
            default:
                errorMessage = error.errorDescription
            }
        } catch {
            errorMessage = "コードを確認できませんでした。もう一度お試しください。"
        }
    }

    private func deleteAccount() async {
        await performSensitiveWork { [self] in
            try await deleteAccountUseCase.execute(userHandle)
            onSignedOut()
        }
    }

    private func performSensitiveWork(_ operation: @escaping () async throws -> Void) async {
        isWorking = true
        errorMessage = nil
        noticeMessage = nil
        defer { isWorking = false }
        do {
            try await operation()
        } catch {
            if case PasskeyAuthorizationError.cancelled = error { return }
            if let apiError = error as? APIError, apiError.isReauthenticationRequired {
                reauthentication.request { [weak self] in
                    await self?.performSensitiveWork(operation)
                }
                return
            }
            if let apiError = error as? APIError {
                switch apiError.errorCode {
                case "invalid_request":
                    errorMessage = "入力内容を確認してください"
                default:
                    errorMessage = apiError.errorDescription
                }
            } else {
                errorMessage = "操作を完了できませんでした。もう一度お試しください。"
            }
        }
    }
}
