import Dependencies
import DependenciesMacros
import Foundation

/// アカウントを削除し、端末のセッションを破棄する
@DependencyClient
nonisolated struct DeleteAccountUseCase: Sendable {
    var execute: @Sendable (_ email: String, _ userHandle: String) async throws -> Void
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
    @Dependency(\.reauthenticationService) private var reauthenticationService

    func execute(email: String, userHandle: String) async throws -> Void {
        try await reauthenticationService.withReauthentication {
            try await passkeyAPIGateway.deleteAccount(email)
        }
        if let userHandle = Data(base64URLEncoded: userHandle) {
            try? await credentialSignalGateway.reportAllAcceptedCredentials(userHandle, [])
        }
        try? emailVerificationFlowRepository.delete()
        try sessionRepository.delete()
    }
}
