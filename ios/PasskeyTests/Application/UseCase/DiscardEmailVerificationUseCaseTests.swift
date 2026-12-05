import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("DiscardEmailVerificationUseCase")
@MainActor
struct DiscardEmailVerificationUseCaseTests {
    @Test("端末に保存した進行中のフローを破棄する")
    func discard() async throws {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)

        try await env.run {
            @Dependency(\.discardEmailVerificationUseCase) var useCase
            try useCase.execute()
        }

        #expect(env.storedFlowID == nil)
    }
}
