import Dependencies
import Foundation
import Observation

/// 重要な操作の前に求められる、現在のメールアドレスでの本人確認
@Observable
final class ReauthenticationViewModel {
    enum Action {
        case sendCodeButtonTapped
        case codeChanged(String)
        case verifyButtonTapped
        case cancelled
    }

    private(set) var isPresented = false
    private(set) var isCodeSent = false
    private(set) var code = ""
    private(set) var isWorking = false
    private(set) var errorMessage: String?

    @ObservationIgnored
    @Dependency(\.startEmailVerificationUseCase) private var startEmailVerificationUseCase
    @ObservationIgnored
    @Dependency(\.verifyReauthenticationUseCase) private var verifyReauthenticationUseCase
    @ObservationIgnored
    private var flow: EmailVerificationFlow?
    @ObservationIgnored
    private var pendingOperation: (() async -> Void)?

    /// 本人確認を求め、確認できたら操作をやり直す
    func request(then operation: @escaping () async -> Void) {
        flow = nil
        code = ""
        errorMessage = nil
        isCodeSent = false
        pendingOperation = operation
        isPresented = true
    }

    @discardableResult
    func send(_ action: Action) -> Task<Void, Never>? {
        switch action {
        case .sendCodeButtonTapped:
            return Task { await sendCode() }
        case .codeChanged(let code):
            self.code = code
        case .verifyButtonTapped:
            return Task { await verify() }
        case .cancelled:
            isPresented = false
            pendingOperation = nil
        }
        return nil
    }

    private func sendCode() async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            flow = try await startEmailVerificationUseCase.execute(nil, .reauthentication)
            code = ""
            isCodeSent = true
        } catch {
            errorMessage = (error as? APIError)?.errorDescription ?? "確認コードを送信できませんでした"
        }
    }

    private func verify() async {
        guard let flow else { return }
        isWorking = true
        errorMessage = nil
        do {
            try await verifyReauthenticationUseCase.execute(flow, code)
        } catch let error as APIError {
            isWorking = false
            switch error.errorCode {
            case "invalid_code":
                errorMessage = "コードが正しくありません"
            case "flow_expired":
                errorMessage = "時間切れです。もう一度コードを送信してください。"
                isCodeSent = false
            default:
                errorMessage = error.errorDescription
            }
            return
        } catch {
            isWorking = false
            errorMessage = "コードを確認できませんでした。もう一度お試しください。"
            return
        }
        isWorking = false
        self.flow = nil
        isPresented = false
        let operation = pendingOperation
        pendingOperation = nil
        await operation?()
    }
}
