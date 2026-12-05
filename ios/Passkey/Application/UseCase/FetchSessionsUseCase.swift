import Dependencies
import DependenciesMacros
import Foundation

/// サインイン中のセッションを取得する
@DependencyClient
nonisolated struct FetchSessionsUseCase: Sendable {
    var execute: @Sendable () async throws -> [UserSession]
}

nonisolated extension FetchSessionsUseCase: DependencyKey {
    static let liveValue: FetchSessionsUseCase = {
        let impl = FetchSessionsUseCaseImpl()
        return FetchSessionsUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var fetchSessionsUseCase: FetchSessionsUseCase {
        get { self[FetchSessionsUseCase.self] }
        set { self[FetchSessionsUseCase.self] = newValue }
    }
}

private nonisolated struct FetchSessionsUseCaseImpl: Sendable {
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway

    func execute() async throws -> [UserSession] {
        try await passkeyAPIGateway.sessions()
    }
}
