import Dependencies
import DependenciesMacros
import Foundation

/// 進行中のメールアドレス確認フローを破棄する
@DependencyClient
nonisolated struct DiscardEmailVerificationUseCase: Sendable {
    var execute: @Sendable () throws -> Void
}

nonisolated extension DiscardEmailVerificationUseCase: DependencyKey {
    static let liveValue: DiscardEmailVerificationUseCase = {
        let impl = DiscardEmailVerificationUseCaseImpl()
        return DiscardEmailVerificationUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var discardEmailVerificationUseCase: DiscardEmailVerificationUseCase {
        get { self[DiscardEmailVerificationUseCase.self] }
        set { self[DiscardEmailVerificationUseCase.self] = newValue }
    }
}

private nonisolated struct DiscardEmailVerificationUseCaseImpl: Sendable {
    @Dependency(\.emailVerificationFlowRepository) private var emailVerificationFlowRepository

    func execute() throws -> Void {
        try emailVerificationFlowRepository.delete()
    }
}
