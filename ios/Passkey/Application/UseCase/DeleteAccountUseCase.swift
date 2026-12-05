import Dependencies
import DependenciesMacros
import Foundation

/// アカウントを削除し、端末のセッションを破棄する
@DependencyClient
nonisolated struct DeleteAccountUseCase: Sendable {
    var execute: @Sendable (_ userHandle: String) async throws -> Void
}

nonisolated extension DeleteAccountUseCase: DependencyKey {
    static let liveValue: DeleteAccountUseCase = {
        let impl = DeleteAccountUseCaseImpl()
        return DeleteAccountUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var deleteAccountUseCase: DeleteAccountUseCase {
        get { self[DeleteAccountUseCase.self] }
        set { self[DeleteAccountUseCase.self] = newValue }
    }
}

private nonisolated struct DeleteAccountUseCaseImpl: Sendable {
    @Dependency(\.sessionRepository) private var sessionRepository
    @Dependency(\.emailVerificationFlowRepository) private var emailVerificationFlowRepository
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway
    @Dependency(\.credentialSignalGateway) private var credentialSignalGateway

    func execute(userHandle: String) async throws -> Void {
        try await passkeyAPIGateway.deleteAccount()
        if let userHandle = Data(base64URLEncoded: userHandle) {
            try? await credentialSignalGateway.reportAllAcceptedCredentials(userHandle, [])
        }
        try? emailVerificationFlowRepository.delete()
        try sessionRepository.delete()
    }
}
