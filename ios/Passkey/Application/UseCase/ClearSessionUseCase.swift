import Dependencies
import DependenciesMacros
import Foundation

/// 端末に保存したセッションを破棄する
@DependencyClient
nonisolated struct ClearSessionUseCase: Sendable {
    var execute: @Sendable () throws -> Void
}

nonisolated extension ClearSessionUseCase: DependencyKey {
    static let liveValue: ClearSessionUseCase = {
        let impl = ClearSessionUseCaseImpl()
        return ClearSessionUseCase(execute: impl.execute)
    }()
}

nonisolated extension DependencyValues {
    var clearSessionUseCase: ClearSessionUseCase {
        get { self[ClearSessionUseCase.self] }
        set { self[ClearSessionUseCase.self] = newValue }
    }
}

private nonisolated struct ClearSessionUseCaseImpl: Sendable {
    @Dependency(\.sessionRepository) private var sessionRepository

    func execute() throws -> Void {
        try sessionRepository.delete()
    }
}
