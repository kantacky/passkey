import Dependencies
import DependenciesMacros
import Foundation

/// セッションを失効する
@DependencyClient
nonisolated struct RevokeSessionUseCase: Sendable {
    var execute: @Sendable (_ id: UUID) async throws -> Void
}

nonisolated extension RevokeSessionUseCase: DependencyKey {
    static let liveValue: RevokeSessionUseCase = {
        let impl = RevokeSessionUseCaseImpl()
        return RevokeSessionUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var revokeSessionUseCase: RevokeSessionUseCase {
        get { self[RevokeSessionUseCase.self] }
        set { self[RevokeSessionUseCase.self] = newValue }
    }
}

private nonisolated struct RevokeSessionUseCaseImpl: Sendable {
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway
    @Dependency(\.reauthenticationService) private var reauthenticationService

    func execute(id: UUID) async throws -> Void {
        try await reauthenticationService.withReauthentication {
            try await passkeyAPIGateway.revokeSession(id)
        }
    }
}
