import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("RevokeSessionUseCase")
@MainActor
struct RevokeSessionUseCaseTests {
    @Test("指定したセッションを失効させる")
    func revoke() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("DELETE", "/sessions/\(Fixture.sessionID.uuidString)", .noContent)

        try await env.run {
            @Dependency(\.revokeSessionUseCase) var useCase
            try await useCase.execute(Fixture.sessionID)
        }

        #expect(env.server.requests("DELETE", "/sessions/\(Fixture.sessionID.uuidString)").count == 1)
    }
}
