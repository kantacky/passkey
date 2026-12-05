import Dependencies
import DependenciesMacros
import Foundation

/// サインアウトする
@DependencyClient
nonisolated struct SignOutUseCase: Sendable {
    var execute: @Sendable () async throws -> Void
}

nonisolated extension SignOutUseCase: DependencyKey {
    static let liveValue: SignOutUseCase = {
        let impl = SignOutUseCaseImpl()
        return SignOutUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var signOutUseCase: SignOutUseCase {
        get { self[SignOutUseCase.self] }
        set { self[SignOutUseCase.self] = newValue }
    }
}

private nonisolated struct SignOutUseCaseImpl: Sendable {
    @Dependency(\.sessionRepository) private var sessionRepository
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway

    func execute() async throws -> Void {
        // サーバー側の失効に失敗しても、端末のセッションは破棄する
        try? await passkeyAPIGateway.signOut()
        try sessionRepository.delete()
    }
}
