import AuthenticationServices
import SwiftUI

@MainActor
@Observable
final class RecoveryCreatePasskeyViewModel {
    @ObservationIgnored let api: any APIClient
    @ObservationIgnored let passkeyService: any PasskeyService
    @ObservationIgnored let sessionStore: any SessionStore

    var errorMessage: String?
    var isWorking = false
    var completedSession: SessionResponse?
    var existingPasskeys: [PasskeyCredential] = []

    init(api: any APIClient, passkeyService: any PasskeyService, sessionStore: any SessionStore) {
        self.api = api
        self.passkeyService = passkeyService
        self.sessionStore = sessionStore
    }

    func createPasskeyButtonTapped() async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let options = try await api.registrationOptions(flowSecret: nil)
            let registration = try await passkeyService.createPasskey(options: options)
            let response = try await api.register(registration, flowSecret: nil)
            guard let token = response.token else { throw APIError.missingSessionToken }
            let session = SessionResponse(token: token)
            try sessionStore.saveSessionToken(session.token)
            existingPasskeys = (try? await api.passkeys()) ?? []
            completedSession = session
        } catch {
            if isCancellation(error) { return }
            errorMessage = "パスキーを作成できませんでした。もう一度お試しください。回復を完了するには新しいパスキーが必要です。"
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
