import Dependencies
import DependenciesMacros
import Foundation

/// パスキーでサインインする
@DependencyClient
nonisolated struct SignInWithPasskeyUseCase: Sendable {
    var execute: @Sendable (_ presentation: AssertionPresentation) async throws -> Void
}

nonisolated extension SignInWithPasskeyUseCase: DependencyKey {
    static let liveValue: SignInWithPasskeyUseCase = {
        let impl = SignInWithPasskeyUseCaseImpl()
        return SignInWithPasskeyUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var signInWithPasskeyUseCase: SignInWithPasskeyUseCase {
        get { self[SignInWithPasskeyUseCase.self] }
        set { self[SignInWithPasskeyUseCase.self] = newValue }
    }
}

private nonisolated struct SignInWithPasskeyUseCaseImpl: Sendable {
    @Dependency(\.sessionRepository) private var sessionRepository
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway
    @Dependency(\.passkeyAuthorizationGateway) private var passkeyAuthorizationGateway
    @Dependency(\.credentialSignalGateway) private var credentialSignalGateway

    func execute(presentation: AssertionPresentation) async throws -> Void {
        let options = try await passkeyAPIGateway.authenticationOptions(false)
        let assertion = try await passkeyAuthorizationGateway.assertPasskey(options, presentation)
        let token: String
        do {
            token = try await passkeyAPIGateway.authenticate(assertion)
        } catch let error as APIError where error.errorCode == "unknown_credential" {
            // 削除済みのパスキーをパスワード管理アプリに伝える
            if let credentialID = Data(base64URLEncoded: assertion.id) {
                try? await credentialSignalGateway.reportUnknownCredential(credentialID)
            }
            throw error
        }
        try sessionRepository.set(token)
    }
}
