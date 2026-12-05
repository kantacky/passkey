import Dependencies
import DependenciesMacros
import Foundation

/// 保存済みのセッションでサインイン中のユーザーを取得する。セッションがなければ nil を返す
@DependencyClient
nonisolated struct RestoreSessionUseCase: Sendable {
    var execute: @Sendable () async throws -> User?
}

nonisolated extension RestoreSessionUseCase: DependencyKey {
    static let liveValue: RestoreSessionUseCase = {
        let impl = RestoreSessionUseCaseImpl()
        return RestoreSessionUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var restoreSessionUseCase: RestoreSessionUseCase {
        get { self[RestoreSessionUseCase.self] }
        set { self[RestoreSessionUseCase.self] = newValue }
    }
}

private nonisolated struct RestoreSessionUseCaseImpl: Sendable {
    @Dependency(\.sessionRepository) private var sessionRepository
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway

    func execute() async throws -> User? {
        guard sessionRepository.get() != nil else { return nil }
        do {
            return try await passkeyAPIGateway.me()
        } catch let error as APIError where error.isUnauthenticated {
            try sessionRepository.delete()
            return nil
        }
    }
}
