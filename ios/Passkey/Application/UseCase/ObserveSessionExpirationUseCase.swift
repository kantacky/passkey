import Dependencies
import DependenciesMacros
import Foundation

/// セッション切れを監視する
@DependencyClient
nonisolated struct ObserveSessionExpirationUseCase: Sendable {
    var execute: @Sendable () -> AsyncStream<Void> = { AsyncStream { $0.finish() } }
}

nonisolated extension ObserveSessionExpirationUseCase: DependencyKey {
    static let liveValue: ObserveSessionExpirationUseCase = {
        let impl = ObserveSessionExpirationUseCaseImpl()
        return ObserveSessionExpirationUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var observeSessionExpirationUseCase: ObserveSessionExpirationUseCase {
        get { self[ObserveSessionExpirationUseCase.self] }
        set { self[ObserveSessionExpirationUseCase.self] = newValue }
    }
}

private nonisolated struct ObserveSessionExpirationUseCaseImpl: Sendable {
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway

    func execute() -> AsyncStream<Void> {
        passkeyAPIGateway.sessionExpirations()
    }
}
