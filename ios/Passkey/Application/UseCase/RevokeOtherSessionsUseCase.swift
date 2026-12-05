import Dependencies
import DependenciesMacros
import Foundation

/// この端末以外のセッションをすべて失効する
@DependencyClient
nonisolated struct RevokeOtherSessionsUseCase: Sendable {
    var execute: @Sendable () async throws -> Void
}

nonisolated extension RevokeOtherSessionsUseCase: DependencyKey {
    static let liveValue: RevokeOtherSessionsUseCase = {
        let impl = RevokeOtherSessionsUseCaseImpl()
        return RevokeOtherSessionsUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var revokeOtherSessionsUseCase: RevokeOtherSessionsUseCase {
        get { self[RevokeOtherSessionsUseCase.self] }
        set { self[RevokeOtherSessionsUseCase.self] = newValue }
    }
}

private nonisolated struct RevokeOtherSessionsUseCaseImpl: Sendable {
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway
    @Dependency(\.reauthenticationService) private var reauthenticationService

    func execute() async throws -> Void {
        try await reauthenticationService.withReauthentication {
            try await passkeyAPIGateway.revokeOtherSessions()
        }
    }
}
