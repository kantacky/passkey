import Dependencies
import DependenciesMacros
import Foundation

/// サインアップのメールアドレスをコードで確認する
@DependencyClient
nonisolated struct VerifySignUpEmailUseCase: Sendable {
    var execute: @Sendable (_ flow: EmailVerificationFlow, _ code: String) async throws -> Void
}

nonisolated extension VerifySignUpEmailUseCase: DependencyKey {
    static let liveValue: VerifySignUpEmailUseCase = {
        let impl = VerifySignUpEmailUseCaseImpl()
        return VerifySignUpEmailUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var verifySignUpEmailUseCase: VerifySignUpEmailUseCase {
        get { self[VerifySignUpEmailUseCase.self] }
        set { self[VerifySignUpEmailUseCase.self] = newValue }
    }
}

private nonisolated struct VerifySignUpEmailUseCaseImpl: Sendable {
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway

    func execute(flow: EmailVerificationFlow, code: String) async throws -> Void {
        _ = try await passkeyAPIGateway.verifyEmail(flow, .code(code), false)
    }
}
