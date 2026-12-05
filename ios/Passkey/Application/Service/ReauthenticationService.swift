import Dependencies
import DependenciesMacros
import Foundation

/// 重要な操作の前に求められるパスキーでの再認証
@DependencyClient
nonisolated struct ReauthenticationService: Sendable {
    var reauthenticate: @Sendable () async throws -> Void
}

nonisolated extension ReauthenticationService: DependencyKey {
    static let liveValue: ReauthenticationService = {
        let impl = ReauthenticationServiceImpl()
        return ReauthenticationService(reauthenticate: impl.reauthenticate)
    }()
}

nonisolated extension DependencyValues {
    var reauthenticationService: ReauthenticationService {
        get { self[ReauthenticationService.self] }
        set { self[ReauthenticationService.self] = newValue }
    }
}

nonisolated extension ReauthenticationService {
    /// 操作を実行し、再認証を求められたら再認証してからもう一度実行する
    func withReauthentication<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch let error as APIError where error.isReauthenticationRequired {
            try await reauthenticate()
            return try await operation()
        }
    }
}

private nonisolated struct ReauthenticationServiceImpl: Sendable {
    @Dependency(\.sessionRepository) private var sessionRepository
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway
    @Dependency(\.passkeyAuthorizationGateway) private var passkeyAuthorizationGateway

    func reauthenticate() async throws {
        let options = try await passkeyAPIGateway.authenticationOptions(true)
        let assertion = try await passkeyAuthorizationGateway.assertPasskey(options, .modal)
        let token = try await passkeyAPIGateway.authenticate(assertion)
        try sessionRepository.set(token)
    }
}
