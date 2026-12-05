import Dependencies
import DependenciesMacros
import Foundation

/// パスキーの名前を変更する。空の名前は既定の名前に戻す
@DependencyClient
nonisolated struct RenamePasskeyUseCase: Sendable {
    var execute: @Sendable (_ id: String, _ name: String) async throws -> PasskeyCredential
}

nonisolated extension RenamePasskeyUseCase: DependencyKey {
    static let liveValue: RenamePasskeyUseCase = {
        let impl = RenamePasskeyUseCaseImpl()
        return RenamePasskeyUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var renamePasskeyUseCase: RenamePasskeyUseCase {
        get { self[RenamePasskeyUseCase.self] }
        set { self[RenamePasskeyUseCase.self] = newValue }
    }
}

private nonisolated struct RenamePasskeyUseCaseImpl: Sendable {
    @Dependency(\.passkeyAPIGateway) private var passkeyAPIGateway

    func execute(id: String, name: String) async throws -> PasskeyCredential {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return try await passkeyAPIGateway.renamePasskey(id, trimmed.isEmpty ? nil : trimmed)
    }
}
