import Dependencies
import DependenciesMacros
import Foundation

/// 本人確認のメールのコードを検証し、再認証済みのセッションに切り替える
@DependencyClient
nonisolated struct VerifyReauthenticationUseCase: Sendable {
    var execute: @Sendable (_ flow: EmailVerificationFlow, _ code: String) async throws -> Void
}

nonisolated extension VerifyReauthenticationUseCase: DependencyKey {
    static let liveValue: VerifyReauthenticationUseCase = {
        let impl = VerifyReauthenticationUseCaseImpl()
        return VerifyReauthenticationUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var verifyReauthenticationUseCase: VerifyReauthenticationUseCase {
        get { self[VerifyReauthenticationUseCase.self] }
        set { self[VerifyReauthenticationUseCase.self] = newValue }
    }
}

private nonisolated struct VerifyReauthenticationUseCaseImpl: Sendable {
    @Dependency(\.sessionRepository) private var sessionRepository
    @Dependency(\.emailVerificationFlowRepository) private var emailVerificationFlowRepository
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway

    func execute(flow: EmailVerificationFlow, code: String) async throws -> Void {
        let result = try await passkeyAPIGateway.verifyEmail(flow, .code(code), true)
        guard let sessionToken = result.sessionToken else { throw APIError.missingSessionToken }
        try sessionRepository.set(sessionToken)
        try? emailVerificationFlowRepository.delete()
    }
}
