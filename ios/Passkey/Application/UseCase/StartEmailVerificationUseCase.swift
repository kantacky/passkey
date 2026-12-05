import Dependencies
import DependenciesMacros
import Foundation

/// 確認メールを送信し、メールアドレス確認フローを始める
@DependencyClient
nonisolated struct StartEmailVerificationUseCase: Sendable {
    var execute: @Sendable (_ email: String, _ purpose: VerificationPurpose) async throws -> EmailVerificationFlow
}

nonisolated extension StartEmailVerificationUseCase: DependencyKey {
    static let liveValue: StartEmailVerificationUseCase = {
        let impl = StartEmailVerificationUseCaseImpl()
        return StartEmailVerificationUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var startEmailVerificationUseCase: StartEmailVerificationUseCase {
        get { self[StartEmailVerificationUseCase.self] }
        set { self[StartEmailVerificationUseCase.self] = newValue }
    }
}

private nonisolated struct StartEmailVerificationUseCaseImpl: Sendable {
    @Dependency(\.emailVerificationFlowRepository) private var emailVerificationFlowRepository
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway
    @Dependency(\.reauthenticationService) private var reauthenticationService

    func execute(email: String, purpose: VerificationPurpose) async throws -> EmailVerificationFlow {
        let flow = try await reauthenticationService.withReauthentication {
            try await passkeyAPIGateway.startEmailVerification(email, purpose)
        }
        try emailVerificationFlowRepository.set(flow)
        return flow
    }
}
