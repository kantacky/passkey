import Dependencies
import DependenciesMacros
import Foundation

/// パスキーを削除し、残っているパスキーをパスワード管理アプリに伝える
@DependencyClient
nonisolated struct DeletePasskeyUseCase: Sendable {
    var execute: @Sendable (_ id: String) async throws -> Void
}

nonisolated extension DeletePasskeyUseCase: DependencyKey {
    static let liveValue: DeletePasskeyUseCase = {
        let impl = DeletePasskeyUseCaseImpl()
        return DeletePasskeyUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var deletePasskeyUseCase: DeletePasskeyUseCase {
        get { self[DeletePasskeyUseCase.self] }
        set { self[DeletePasskeyUseCase.self] = newValue }
    }
}

private nonisolated struct DeletePasskeyUseCaseImpl: Sendable {
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway
    @Dependency(\.credentialSignalGateway) private var credentialSignalGateway
    @Dependency(\.reauthenticationService) private var reauthenticationService

    func execute(id: String) async throws -> Void {
        let acceptedCredentialIDs = try await reauthenticationService.withReauthentication {
            try await passkeyAPIGateway.deletePasskey(id)
        }
        if let user = try? await passkeyAPIGateway.me(),
            let userHandle = Data(base64URLEncoded: user.userHandle)
        {
            try? await credentialSignalGateway.reportAllAcceptedCredentials(
                userHandle, acceptedCredentialIDs.compactMap(Data.init(base64URLEncoded:)))
        }
    }
}
