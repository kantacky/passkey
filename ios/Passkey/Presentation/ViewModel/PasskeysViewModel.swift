import Dependencies
import Foundation
import Observation

@Observable
final class PasskeysViewModel {
    enum Action {
        case onAppear
        case pulledToRefresh
        case addButtonTapped
        case deleteButtonTapped(PasskeyCredential)
        case deleteConfirmed
        case deleteCancelled
        case renameButtonTapped(PasskeyCredential)
        case renameTextChanged(String)
        case renameSaveButtonTapped
        case renameCancelled
        case revokeOtherSessionsButtonTapped
    }

    private(set) var passkeys: [PasskeyCredential] = []
    private(set) var isLoading = false
    private(set) var isWorking = false
    private(set) var errorMessage: String?
    private(set) var noticeMessage: String?
    private(set) var deletionCandidate: PasskeyCredential?
    private(set) var renameCandidate: PasskeyCredential?
    private(set) var renameText = ""
    private(set) var showsRevokeOtherSessions = false
    let reauthentication = ReauthenticationViewModel()

    @ObservationIgnored
    @Dependency(\.fetchPasskeysUseCase) private var fetchPasskeysUseCase
    @ObservationIgnored
    @Dependency(\.addPasskeyUseCase) private var addPasskeyUseCase
    @ObservationIgnored
    @Dependency(\.deletePasskeyUseCase) private var deletePasskeyUseCase
    @ObservationIgnored
    @Dependency(\.renamePasskeyUseCase) private var renamePasskeyUseCase
    @ObservationIgnored
    @Dependency(\.revokeOtherSessionsUseCase) private var revokeOtherSessionsUseCase

    @discardableResult
    func send(_ action: Action) -> Task<Void, Never>? {
        switch action {
        case .onAppear:
            return Task { await load(showsProgress: true) }
        case .pulledToRefresh:
            return Task { await load(showsProgress: false) }
        case .addButtonTapped:
            return Task { await addPasskey() }
        case .deleteButtonTapped(let passkey):
            deletionCandidate = passkey
        case .deleteConfirmed:
            return Task { await deletePasskey() }
        case .deleteCancelled:
            deletionCandidate = nil
        case .renameButtonTapped(let passkey):
            renameCandidate = passkey
            renameText = passkey.customName ?? ""
        case .renameTextChanged(let text):
            renameText = text
        case .renameSaveButtonTapped:
            return Task { await renamePasskey() }
        case .renameCancelled:
            renameCandidate = nil
        case .revokeOtherSessionsButtonTapped:
            return Task { await revokeOtherSessions() }
        }
        return nil
    }

    private func load(showsProgress: Bool) async {
        if showsProgress { isLoading = true }
        defer { isLoading = false }
        do {
            passkeys = try await fetchPasskeysUseCase.execute()
        } catch {
            errorMessage = "パスキー一覧を読み込めませんでした"
        }
    }

    private func addPasskey() async {
        await performSensitiveWork { [self] in
            let passkey = try await addPasskeyUseCase.execute()
            passkeys = try await fetchPasskeysUseCase.execute()
            if passkey?.backupEligible == false {
                noticeMessage = "パスキーを作成しました。次回からこのパスキーでサインインできます。このパスキーはこの端末（またはセキュリティキー）でのみ使えます。"
            } else {
                noticeMessage = "パスキーを作成しました。次回からこのパスキーでサインインできます。"
            }
            showsRevokeOtherSessions = true
        }
    }

    private func deletePasskey() async {
        guard let passkey = deletionCandidate else { return }
        deletionCandidate = nil
        await performSensitiveWork { [self] in
            try await deletePasskeyUseCase.execute(passkey.id)
            passkeys = try await fetchPasskeysUseCase.execute()
            noticeMessage = "パスキーを削除しました。このパスキーは今後どの端末でも使えません。端末のパスワード管理からもこのパスキーを削除できます。"
            showsRevokeOtherSessions = true
        }
    }

    private func renamePasskey() async {
        guard let passkey = renameCandidate else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            _ = try await renamePasskeyUseCase.execute(passkey.id, renameText)
            passkeys = try await fetchPasskeysUseCase.execute()
            renameCandidate = nil
        } catch {
            errorMessage = "名前を変更できませんでした"
        }
    }

    private func revokeOtherSessions() async {
        await performSensitiveWork { [self] in
            try await revokeOtherSessionsUseCase.execute()
            showsRevokeOtherSessions = false
            noticeMessage = "他のセッションをすべてサインアウトしました。"
        }
    }

    private func performSensitiveWork(_ operation: @escaping () async throws -> Void) async {
        isWorking = true
        errorMessage = nil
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
                case "last_passkey":
                    errorMessage = "別のパスキーを追加してから削除してください"
                default:
                    errorMessage = apiError.errorDescription
                }
            } else {
                errorMessage = "操作を完了できませんでした。もう一度お試しください。"
            }
        }
    }
}
