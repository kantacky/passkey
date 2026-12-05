import Dependencies
import DependenciesMacros
import Foundation

/// 回復セッションで新しいパスキーを作成して回復を完了し、残っているパスキーを返す
@DependencyClient
nonisolated struct CompleteRecoveryUseCase: Sendable {
    var execute: @Sendable () async throws -> [PasskeyCredential]
}

nonisolated extension CompleteRecoveryUseCase: DependencyKey {
    static let liveValue: CompleteRecoveryUseCase = {
        let impl = CompleteRecoveryUseCaseImpl()
        return CompleteRecoveryUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var completeRecoveryUseCase: CompleteRecoveryUseCase {
        get { self[CompleteRecoveryUseCase.self] }
        set { self[CompleteRecoveryUseCase.self] = newValue }
    }
}

private nonisolated struct CompleteRecoveryUseCaseImpl: Sendable {
    @Dependency(\.sessionRepository) private var sessionRepository
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway
    @Dependency(\.passkeyAuthorizationGateway) private var passkeyAuthorizationGateway

    func execute() async throws -> [PasskeyCredential] {
        let options = try await passkeyAPIGateway.registrationOptions(nil)
        let credential = try await passkeyAuthorizationGateway.createPasskey(options)
        let response = try await passkeyAPIGateway.register(credential, nil)
        guard let sessionToken = response.sessionToken else { throw APIError.missingSessionToken }
        try sessionRepository.set(sessionToken)
        return (try? await passkeyAPIGateway.passkeys()) ?? []
    }
}
