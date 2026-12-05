import Dependencies
import Foundation
import Observation

@Observable
final class SessionsViewModel {
    enum Action {
        case onAppear
        case pulledToRefresh
        case revokeButtonTapped(UserSession)
        case revokeOthersButtonTapped
    }

    private(set) var sessions: [UserSession] = []
    private(set) var isLoading = false
    private(set) var isWorking = false
    private(set) var errorMessage: String?
    private(set) var noticeMessage: String?

    @ObservationIgnored
    @Dependency(\.fetchSessionsUseCase) private var fetchSessionsUseCase
    @ObservationIgnored
    @Dependency(\.revokeSessionUseCase) private var revokeSessionUseCase
    @ObservationIgnored
    @Dependency(\.revokeOtherSessionsUseCase) private var revokeOtherSessionsUseCase

    @discardableResult
    func send(_ action: Action) -> Task<Void, Never> {
        switch action {
        case .onAppear:
            Task { await load(showsProgress: true) }
        case .pulledToRefresh:
            Task { await load(showsProgress: false) }
        case .revokeButtonTapped(let session):
            Task {
                await performSensitiveWork {
                    try await revokeSessionUseCase.execute(session.id)
                    sessions = try await fetchSessionsUseCase.execute()
                    noticeMessage = "セッションを失効しました"
                }
            }
        case .revokeOthersButtonTapped:
            Task {
                await performSensitiveWork {
                    try await revokeOtherSessionsUseCase.execute()
                    sessions = try await fetchSessionsUseCase.execute()
                    noticeMessage = "他のセッションをすべてサインアウトしました"
                }
            }
        }
    }

    private func load(showsProgress: Bool) async {
        if showsProgress { isLoading = true }
        defer { isLoading = false }
        do {
            sessions = try await fetchSessionsUseCase.execute()
        } catch {
            errorMessage = "セッション一覧を読み込めませんでした"
        }
    }

    private func performSensitiveWork(_ operation: () async throws -> Void) async {
        isWorking = true
        errorMessage = nil
        noticeMessage = nil
        defer { isWorking = false }
        do {
            try await operation()
        } catch {
            if case PasskeyAuthorizationError.cancelled = error { return }
            errorMessage = "操作を完了できませんでした。もう一度お試しください。"
        }
    }
}
