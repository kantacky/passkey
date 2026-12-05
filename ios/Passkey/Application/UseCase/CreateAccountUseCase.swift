import Dependencies
import DependenciesMacros
import Foundation

/// 確認済みのメールアドレスでパスキーを作成し、アカウントを作成してサインインする
@DependencyClient
nonisolated struct CreateAccountUseCase: Sendable {
    var execute: @Sendable (_ flow: EmailVerificationFlow) async throws -> Void
}

nonisolated extension CreateAccountUseCase: DependencyKey {
    static let liveValue: CreateAccountUseCase = {
        let impl = CreateAccountUseCaseImpl()
        return CreateAccountUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var createAccountUseCase: CreateAccountUseCase {
        get { self[CreateAccountUseCase.self] }
        set { self[CreateAccountUseCase.self] = newValue }
    }
}

private nonisolated struct CreateAccountUseCaseImpl: Sendable {
    @Dependency(\.sessionRepository) private var sessionRepository
    @Dependency(\.emailVerificationFlowRepository) private var emailVerificationFlowRepository
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway
    @Dependency(\.passkeyAuthorizationGateway) private var passkeyAuthorizationGateway

    func execute(flow: EmailVerificationFlow) async throws -> Void {
        let options = try await passkeyAPIGateway.registrationOptions(flow.secret)
        let credential = try await passkeyAuthorizationGateway.createPasskey(options)
        let response = try await passkeyAPIGateway.register(credential, flow.secret)
        guard let sessionToken = response.sessionToken else { throw APIError.missingSessionToken }
        try? emailVerificationFlowRepository.delete()
        try sessionRepository.set(sessionToken)
    }
}
