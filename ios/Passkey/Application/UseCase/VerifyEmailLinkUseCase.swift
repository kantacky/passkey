import Dependencies
import DependenciesMacros
import Foundation

/// メールのリンクでメールアドレスを確認する。サインインした場合は true を返す
@DependencyClient
nonisolated struct VerifyEmailLinkUseCase: Sendable {
    var execute: @Sendable (_ url: URL) async throws -> Bool
}

nonisolated extension VerifyEmailLinkUseCase: DependencyKey {
    static let liveValue: VerifyEmailLinkUseCase = {
        let impl = VerifyEmailLinkUseCaseImpl()
        return VerifyEmailLinkUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var verifyEmailLinkUseCase: VerifyEmailLinkUseCase {
        get { self[VerifyEmailLinkUseCase.self] }
        set { self[VerifyEmailLinkUseCase.self] = newValue }
    }
}

private nonisolated struct VerifyEmailLinkUseCaseImpl: Sendable {
    @Dependency(\.sessionRepository) private var sessionRepository
    @Dependency(\.emailVerificationFlowRepository) private var emailVerificationFlowRepository
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway
    @Dependency(\.credentialSignalGateway) private var credentialSignalGateway

    func execute(url: URL) async throws -> Bool {
        guard url.path == "/app/verify",
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let fragment = components.fragment
        else {
            return false
        }
        guard
            let flowIDString = components.queryItems?.first(where: { $0.name == "flow" })?.value,
            let flowID = UUID(uuidString: flowIDString),
            fragment.hasPrefix("token=")
        else {
            throw EmailLinkError.malformed
        }
        guard let flow = emailVerificationFlowRepository.get(), flow.id == flowID else {
            throw EmailLinkError.flowMismatch
        }
        let token = String(fragment.dropFirst("token=".count))
        let result = try await passkeyAPIGateway.verifyEmail(flow, .token(token), true)
        guard let sessionToken = result.sessionToken else { return false }
        try? emailVerificationFlowRepository.delete()
        try sessionRepository.set(sessionToken)
        if let email = result.email,
            let user = try? await passkeyAPIGateway.me(),
            let userHandle = Data(base64URLEncoded: user.userHandle)
        {
            try? await credentialSignalGateway.reportUserDetailsUpdate(userHandle, email)
        }
        return true
    }
}
