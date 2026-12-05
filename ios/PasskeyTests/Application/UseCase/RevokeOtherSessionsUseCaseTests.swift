import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("RevokeOtherSessionsUseCase")
@MainActor
struct RevokeOtherSessionsUseCaseTests {
    @Test("この端末以外のセッションをすべて失効させる")
    func revokeOthers() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("POST", "/sessions/revoke-others", .noContent)

        try await env.run {
            @Dependency(\.revokeOtherSessionsUseCase) var useCase
            try await useCase.execute()
        }

        #expect(env.server.requests("POST", "/sessions/revoke-others").count == 1)
        #expect(env.sessionToken == "old-token")
    }
}
