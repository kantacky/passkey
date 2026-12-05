import AuthenticationServices
import SwiftUI

@MainActor
@Observable
final class PasskeysViewModel {
    @ObservationIgnored let api: any APIClient
    @ObservationIgnored let passkeyService: any PasskeyService
    @ObservationIgnored let signalService: any CredentialSignalService
    @ObservationIgnored let sessionStore: any SessionStore

    var passkeys: [PasskeyCredential] = []
    var isLoading = false
    var isWorking = false
    var errorMessage: String?
    var deletionCandidate: PasskeyCredential?
    var renameCandidate: PasskeyCredential?
    var renameText = ""
    var showRevokeOthersPrompt = false
    var showsAddPasskeyExplanation = false
    var noticeMessage: String?

    init(
        api: any APIClient,
        passkeyService: any PasskeyService,
        signalService: any CredentialSignalService,
        sessionStore: any SessionStore
    ) {
        self.api = api
        self.passkeyService = passkeyService
        self.signalService = signalService
        self.sessionStore = sessionStore
    }

    func task() async {
        isLoading = true
        defer { isLoading = false }
        do {
            passkeys = try await api.passkeys()
        } catch {
            errorMessage = "パスキー一覧を読み込めませんでした"
        }
    }

    func addPasskeyButtonTapped() async {
        await performSensitiveWork {
            let options = try await api.registrationOptions(flowSecret: nil)
            let registration = try await passkeyService.createPasskey(options: options)
            let response = try await api.register(registration, flowSecret: nil)
            passkeys = try await api.passkeys()
            if response.passkey?.backupEligible == false {
                noticeMessage = "パスキーを作成しました。次回からこのパスキーでサインインできます。このパスキーはこの端末（またはセキュリティキー）でのみ使えます。"
            } else {
                noticeMessage = "パスキーを作成しました。次回からこのパスキーでサインインできます。"
            }
            showsAddPasskeyExplanation = false
            showRevokeOthersPrompt = true
        }
    }

    func deleteButtonTapped(_ passkey: PasskeyCredential) {
        deletionCandidate = passkey
    }

    func cancelDeleteButtonTapped() {
        deletionCandidate = nil
    }

    func confirmDeleteButtonTapped() async {
        guard let passkey = deletionCandidate else { return }
        await performSensitiveWork {
            let response = try await api.deletePasskey(id: passkey.id)
            passkeys = try await api.passkeys()
            if let user = try? await api.me(),
                let userHandle = Data(base64URLEncoded: user.userHandle)
            {
                let ids = response.allAcceptedCredentialIds.compactMap(Data.init(base64URLEncoded:))
                try? await signalService.reportAllAcceptedCredentials(
                    userHandle: userHandle, acceptedCredentialIDs: ids)
            }
            deletionCandidate = nil
            noticeMessage = "パスキーを削除しました。このパスキーは今後どの端末でも使えません。端末のパスワード管理からもこのパスキーを削除できます。"
            showRevokeOthersPrompt = true
        }
    }

    func renameButtonTapped(_ passkey: PasskeyCredential) {
        renameCandidate = passkey
        renameText = passkey.customName ?? ""
    }

    func saveRenameButtonTapped() async {
        guard let passkey = renameCandidate else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
            _ = try await api.renamePasskey(id: passkey.id, name: trimmed.isEmpty ? nil : trimmed)
            passkeys = try await api.passkeys()
            renameCandidate = nil
        } catch {
            errorMessage = "名前を変更できませんでした"
        }
    }

    func revokeOtherSessionsButtonTapped() async {
        await performSensitiveWork {
            try await api.revokeOtherSessions()
            showRevokeOthersPrompt = false
            noticeMessage = "他のセッションをすべてサインアウトしました。"
        }
    }

    private func performSensitiveWork(_ operation: () async throws -> Void) async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await withReauthentication(
                api: api, passkeyService: passkeyService, sessionStore: sessionStore,
                operation: operation)
        } catch {
            if isCancellation(error) { return }
            if let apiError = error as? APIError {
                switch apiError.errorCode {
                case "last_passkey":
                    errorMessage = "別のパスキーを追加してから削除してください"
                case "recently_recovered":
                    errorMessage = "アカウント回復から 24 時間はこの操作を実行できません"
                default:
                    errorMessage = apiError.errorDescription
                }
            } else {
                errorMessage = "操作を完了できませんでした。もう一度お試しください。"
            }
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
