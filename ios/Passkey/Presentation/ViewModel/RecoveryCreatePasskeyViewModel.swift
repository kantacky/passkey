import Dependencies
import Foundation
import Observation

@Observable
final class RecoveryCreatePasskeyViewModel {
    enum Action {
        case createPasskeyButtonTapped
        case continueButtonTapped
    }

    private(set) var isCompleted = false
    private(set) var existingPasskeys: [PasskeyCredential] = []
    private(set) var isWorking = false
    private(set) var errorMessage: String?

    @ObservationIgnored
    @Dependency(\.completeRecoveryUseCase) private var completeRecoveryUseCase
    @ObservationIgnored
    private let onCompleted: () -> Void

    init(onCompleted: @escaping () -> Void) {
        self.onCompleted = onCompleted
    }

    func send(_ action: Action) {
        switch action {
        case .createPasskeyButtonTapped:
            Task { await completeRecovery() }
        case .continueButtonTapped:
            onCompleted()
        }
    }

    private func completeRecovery() async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            existingPasskeys = try await completeRecoveryUseCase.execute()
            isCompleted = true
        } catch {
            if case PasskeyAuthorizationError.cancelled = error { return }
            errorMessage = "パスキーを作成できませんでした。もう一度お試しください。回復を完了するには新しいパスキーが必要です。"
        }
    }
}
