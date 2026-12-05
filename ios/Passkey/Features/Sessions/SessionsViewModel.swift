import AuthenticationServices
import SwiftUI

@MainActor
@Observable
final class SessionsViewModel {
    @ObservationIgnored let api: any APIClient
    @ObservationIgnored let passkeyService: any PasskeyService
    @ObservationIgnored let sessionStore: any SessionStore

    var sessions: [UserSession] = []
    var isLoading = false
    var isWorking = false
    var errorMessage: String?
    var noticeMessage: String?

    init(api: any APIClient, passkeyService: any PasskeyService, sessionStore: any SessionStore) {
        self.api = api
        self.passkeyService = passkeyService
        self.sessionStore = sessionStore
    }

    func task() async {
        isLoading = true
        defer { isLoading = false }
        do {
            sessions = try await api.sessions()
        } catch {
            errorMessage = "セッション一覧を読み込めませんでした"
        }
    }

    func revokeButtonTapped(_ session: UserSession) async {
        await performSensitiveWork {
            try await api.revokeSession(id: session.id)
            sessions = try await api.sessions()
            noticeMessage = "セッションを失効しました"
        }
    }

    func revokeOthersButtonTapped() async {
        await performSensitiveWork {
            try await api.revokeOtherSessions()
            sessions = try await api.sessions()
            noticeMessage = "他のセッションをすべてサインアウトしました"
        }
    }

    private func performSensitiveWork(_ operation: () async throws -> Void) async {
        isWorking = true
        errorMessage = nil
        noticeMessage = nil
        defer { isWorking = false }
        do {
            try await withReauthentication(
                api: api, passkeyService: passkeyService, sessionStore: sessionStore,
                operation: operation)
        } catch {
            if isCancellation(error) { return }
            errorMessage = "操作を完了できませんでした。もう一度お試しください。"
        }
    }

    private func isCancellation(_ error: any Error) -> Bool {
        if case PasskeyServiceError.cancelled = error { return true }
        if let authorizationError = error as? ASAuthorizationError {
            return authorizationError.code == .canceled
        }
        return false
    }
}
