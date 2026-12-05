import Dependencies
import DependenciesMacros
import Foundation

/// 登録済みのパスキーを取得する
@DependencyClient
nonisolated struct FetchPasskeysUseCase: Sendable {
    var execute: @Sendable () async throws -> [PasskeyCredential]
}

nonisolated extension FetchPasskeysUseCase: DependencyKey {
    static let liveValue: FetchPasskeysUseCase = {
        let impl = FetchPasskeysUseCaseImpl()
        return FetchPasskeysUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var fetchPasskeysUseCase: FetchPasskeysUseCase {
        get { self[FetchPasskeysUseCase.self] }
        set { self[FetchPasskeysUseCase.self] = newValue }
    }
}

private nonisolated struct FetchPasskeysUseCaseImpl: Sendable {
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway

    func execute() async throws -> [PasskeyCredential] {
        try await passkeyAPIGateway.passkeys()
    }
}
