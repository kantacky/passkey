import Dependencies
import DependenciesMacros
import Foundation

/// アカウント回復のメールアドレスをコードで確認し、回復セッションでサインインする
@DependencyClient
nonisolated struct VerifyRecoveryEmailUseCase: Sendable {
    var execute: @Sendable (_ flow: EmailVerificationFlow, _ code: String) async throws -> Void
}

nonisolated extension VerifyRecoveryEmailUseCase: DependencyKey {
    static let liveValue: VerifyRecoveryEmailUseCase = {
        let impl = VerifyRecoveryEmailUseCaseImpl()
        return VerifyRecoveryEmailUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var verifyRecoveryEmailUseCase: VerifyRecoveryEmailUseCase {
        get { self[VerifyRecoveryEmailUseCase.self] }
        set { self[VerifyRecoveryEmailUseCase.self] = newValue }
    }
}

private nonisolated struct VerifyRecoveryEmailUseCaseImpl: Sendable {
    @Dependency(\.sessionRepository) private var sessionRepository
    @Dependency(\.emailVerificationFlowRepository) private var emailVerificationFlowRepository
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway

    func execute(flow: EmailVerificationFlow, code: String) async throws -> Void {
        let result = try await passkeyAPIGateway.verifyEmail(flow, .code(code), false)
        try? emailVerificationFlowRepository.delete()
        guard let sessionToken = result.sessionToken else { throw APIError.missingSessionToken }
        try sessionRepository.set(sessionToken)
    }
}
