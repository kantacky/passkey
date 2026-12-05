import Dependencies
import DependenciesMacros
import Foundation

/// メールアドレス確認フローの状態を取得する
@DependencyClient
nonisolated struct FetchEmailVerificationStatusUseCase: Sendable {
    var execute: @Sendable (_ flow: EmailVerificationFlow) async throws -> VerificationStatus
}

nonisolated extension FetchEmailVerificationStatusUseCase: DependencyKey {
    static let liveValue: FetchEmailVerificationStatusUseCase = {
        let impl = FetchEmailVerificationStatusUseCaseImpl()
        return FetchEmailVerificationStatusUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var fetchEmailVerificationStatusUseCase: FetchEmailVerificationStatusUseCase {
        get { self[FetchEmailVerificationStatusUseCase.self] }
        set { self[FetchEmailVerificationStatusUseCase.self] = newValue }
    }
}

private nonisolated struct FetchEmailVerificationStatusUseCaseImpl: Sendable {
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway

    func execute(flow: EmailVerificationFlow) async throws -> VerificationStatus {
        try await passkeyAPIGateway.emailVerificationStatus(flow)
    }
}
