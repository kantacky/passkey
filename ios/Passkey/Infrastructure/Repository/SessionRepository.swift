import Dependencies
import DependenciesMacros
import Foundation

/// サインイン中のセッショントークンを永続化する
@DependencyClient
nonisolated struct SessionRepository: Sendable {
    var get: @Sendable () -> String?
    var set: @Sendable (_ token: String) throws -> Void
    var delete: @Sendable () throws -> Void
}

nonisolated extension SessionRepository: DependencyKey {
    static let liveValue: SessionRepository = {
        let impl = SessionRepositoryImpl()
        return SessionRepository(
            get: impl.get,
            set: impl.set,
            delete: impl.delete
        )
    }()
}

nonisolated extension DependencyValues {
    var sessionRepository: SessionRepository {
        get { self[SessionRepository.self] }
        set { self[SessionRepository.self] = newValue }
    }
}

private nonisolated struct SessionRepositoryImpl: Sendable {
    private static let account = "session-token"

    @Dependency(\.keychainClient) private var keychainClient

    func get() -> String? {
        keychainClient.string(Self.account)
    }

    func set(_ token: String) throws {
        try keychainClient.setString(token, Self.account)
    }

    func delete() throws {
        try keychainClient.delete(Self.account)
    }
}
