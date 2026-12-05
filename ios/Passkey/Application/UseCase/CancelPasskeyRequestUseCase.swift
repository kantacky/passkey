import Dependencies
import DependenciesMacros
import Foundation

/// 表示中のパスキー UI を取り消す
@DependencyClient
nonisolated struct CancelPasskeyRequestUseCase: Sendable {
    var execute: @Sendable () async -> Void
}

nonisolated extension CancelPasskeyRequestUseCase: DependencyKey {
    static let liveValue: CancelPasskeyRequestUseCase = {
        let impl = CancelPasskeyRequestUseCaseImpl()
        return CancelPasskeyRequestUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var cancelPasskeyRequestUseCase: CancelPasskeyRequestUseCase {
        get { self[CancelPasskeyRequestUseCase.self] }
        set { self[CancelPasskeyRequestUseCase.self] = newValue }
    }
}

private nonisolated struct CancelPasskeyRequestUseCaseImpl: Sendable {
    @Dependency(\.passkeyAuthorizationGateway) private var passkeyAuthorizationGateway

    func execute() async -> Void {
        await passkeyAuthorizationGateway.cancel()
    }
}
