import Dependencies
import Foundation
import Observation

@Observable
final class RootViewModel {
    enum Action {
        case onAppear
        case urlOpened(URL)
        case signedIn
        case signedOut
        case emailLinkAlertDismissed
    }

    enum State: Equatable {
        case loading
        case unauthenticated
        case authenticated(User)
    }

    private(set) var state = State.loading
    private(set) var emailLinkMessage: String?

    @ObservationIgnored
    @Dependency(\.restoreSessionUseCase) private var restoreSessionUseCase
    @ObservationIgnored
    @Dependency(\.clearSessionUseCase) private var clearSessionUseCase
    @ObservationIgnored
    @Dependency(\.observeSessionExpirationUseCase) private var observeSessionExpirationUseCase
    @ObservationIgnored
    @Dependency(\.verifyEmailLinkUseCase) private var verifyEmailLinkUseCase
    @ObservationIgnored
    private var observationTask: Task<Void, Never>?

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            guard observationTask == nil else { return }
            observationTask = Task { await observeSessionExpiration() }
            Task { await restoreSession() }
        case .urlOpened(let url):
            Task { await verifyEmailLink(url) }
        case .signedIn:
            Task { await restoreSession() }
        case .signedOut:
            state = .unauthenticated
        case .emailLinkAlertDismissed:
            emailLinkMessage = nil
        }
    }

    private func restoreSession() async {
        do {
            if let user = try await restoreSessionUseCase.execute() {
                state = .authenticated(user)
            } else {
                state = .unauthenticated
            }
        } catch {
            state = .unauthenticated
        }
    }

    private func observeSessionExpiration() async {
        for await _ in observeSessionExpirationUseCase.execute() {
            try? clearSessionUseCase.execute()
            state = .unauthenticated
        }
    }

    private func verifyEmailLink(_ url: URL) async {
        do {
            guard try await verifyEmailLinkUseCase.execute(url) else { return }
            emailLinkMessage = nil
            await restoreSession()
        } catch EmailLinkError.malformed {
            emailLinkMessage = "メールのリンクを解釈できませんでした。メールに記載の 6 桁コードを入力してください。"
        } catch EmailLinkError.flowMismatch {
            emailLinkMessage = "登録を始めた画面で、メールに記載の 6 桁コードを入力してください。"
        } catch let error as APIError {
            emailLinkMessage = error.errorDescription
        } catch {
            emailLinkMessage = "メールのリンクを確認できませんでした。コードを入力してください。"
        }
    }
}
