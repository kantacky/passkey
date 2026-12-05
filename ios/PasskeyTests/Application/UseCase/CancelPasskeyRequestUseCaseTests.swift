import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("CancelPasskeyRequestUseCase")
@MainActor
struct CancelPasskeyRequestUseCaseTests {
    @Test("表示中のパスキーのリクエストを取り消す")
    func cancel() async {
        let env = TestEnvironment()

        await env.run {
            @Dependency(\.cancelPasskeyRequestUseCase) var useCase
            await useCase.execute()
        }

        #expect(env.authenticator.cancelCount == 1)
    }
}
