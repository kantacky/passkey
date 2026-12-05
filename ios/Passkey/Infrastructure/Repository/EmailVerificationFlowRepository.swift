import Dependencies
import DependenciesMacros
import Foundation

/// 進行中のメールアドレス確認フローを永続化する。メールのリンクを開いたときに照合する。
@DependencyClient
nonisolated struct EmailVerificationFlowRepository: Sendable {
    var get: @Sendable () -> EmailVerificationFlow?
    var set: @Sendable (_ flow: EmailVerificationFlow) throws -> Void
    var delete: @Sendable () throws -> Void
}

nonisolated extension EmailVerificationFlowRepository: DependencyKey {
    static let liveValue: EmailVerificationFlowRepository = {
        let impl = EmailVerificationFlowRepositoryImpl()
        return EmailVerificationFlowRepository(
            get: impl.get,
            set: impl.set,
            delete: impl.delete
        )
    }()
}

nonisolated extension DependencyValues {
    var emailVerificationFlowRepository: EmailVerificationFlowRepository {
        get { self[EmailVerificationFlowRepository.self] }
        set { self[EmailVerificationFlowRepository.self] = newValue }
    }
}

private nonisolated struct EmailVerificationFlowRepositoryImpl: Sendable {
    private static let idAccount = "active-flow-id"
    private static let secretAccount = "active-flow-secret"
    private static let expiresAtAccount = "active-flow-expires-at"

    @Dependency(\.keychainClient) private var keychainClient

    func get() -> EmailVerificationFlow? {
        guard let idString = keychainClient.string(Self.idAccount),
            let id = UUID(uuidString: idString),
            let secret = keychainClient.string(Self.secretAccount)
        else {
            return nil
        }
        let expiresAt =
            keychainClient.string(Self.expiresAtAccount)
            .flatMap(TimeInterval.init)
            .map(Date.init(timeIntervalSince1970:)) ?? .distantFuture
        return EmailVerificationFlow(id: id, secret: secret, expiresAt: expiresAt)
    }

    func set(_ flow: EmailVerificationFlow) throws {
        try keychainClient.setString(flow.id.uuidString, Self.idAccount)
        try keychainClient.setString(flow.secret, Self.secretAccount)
        try keychainClient.setString(
            String(flow.expiresAt.timeIntervalSince1970), Self.expiresAtAccount)
    }

    func delete() throws {
        try keychainClient.delete(Self.idAccount)
        try keychainClient.delete(Self.secretAccount)
        try keychainClient.delete(Self.expiresAtAccount)
    }
}
