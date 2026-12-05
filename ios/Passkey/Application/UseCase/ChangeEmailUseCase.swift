import Dependencies
import DependenciesMacros
import Foundation

/// 新しいメールアドレスをコードで確認して変更し、変更後のメールアドレスを返す
@DependencyClient
nonisolated struct ChangeEmailUseCase: Sendable {
    var execute: @Sendable (_ flow: EmailVerificationFlow, _ code: String, _ newEmail: String, _ userHandle: String) async throws -> String
}

nonisolated extension ChangeEmailUseCase: DependencyKey {
    static let liveValue: ChangeEmailUseCase = {
        let impl = ChangeEmailUseCaseImpl()
        return ChangeEmailUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var changeEmailUseCase: ChangeEmailUseCase {
        get { self[ChangeEmailUseCase.self] }
        set { self[ChangeEmailUseCase.self] = newValue }
    }
}

private nonisolated struct ChangeEmailUseCaseImpl: Sendable {
    @Dependency(\.sessionRepository) private var sessionRepository
    @Dependency(\.emailVerificationFlowRepository) private var emailVerificationFlowRepository
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway
    @Dependency(\.credentialSignalGateway) private var credentialSignalGateway

    func execute(flow: EmailVerificationFlow, code: String, newEmail: String, userHandle: String) async throws -> String {
        let result = try await passkeyAPIGateway.verifyEmail(flow, .code(code), true)
        guard let sessionToken = result.sessionToken else { throw APIError.missingSessionToken }
        try sessionRepository.set(sessionToken)
        try? emailVerificationFlowRepository.delete()
        let verifiedEmail = result.email ?? newEmail
        if let userHandle = Data(base64URLEncoded: userHandle) {
            try? await credentialSignalGateway.reportUserDetailsUpdate(userHandle, verifiedEmail)
        }
        return verifiedEmail
    }
}
