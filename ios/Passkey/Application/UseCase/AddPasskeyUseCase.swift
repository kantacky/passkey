import Dependencies
import DependenciesMacros
import Foundation

/// パスキーを追加し、作成したパスキーを返す
@DependencyClient
nonisolated struct AddPasskeyUseCase: Sendable {
    var execute: @Sendable () async throws -> PasskeyCredential?
}

nonisolated extension AddPasskeyUseCase: DependencyKey {
    static let liveValue: AddPasskeyUseCase = {
        let impl = AddPasskeyUseCaseImpl()
        return AddPasskeyUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var addPasskeyUseCase: AddPasskeyUseCase {
        get { self[AddPasskeyUseCase.self] }
        set { self[AddPasskeyUseCase.self] = newValue }
    }
}

private nonisolated struct AddPasskeyUseCaseImpl: Sendable {
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway
    @Dependency(\.passkeyAuthorizationGateway) private var passkeyAuthorizationGateway
    @Dependency(\.reauthenticationService) private var reauthenticationService

    func execute() async throws -> PasskeyCredential? {
        try await reauthenticationService.withReauthentication {
            let options = try await passkeyAPIGateway.registrationOptions(nil)
            let credential = try await passkeyAuthorizationGateway.createPasskey(options)
            return try await passkeyAPIGateway.register(credential, nil).passkey
        }
    }
}
