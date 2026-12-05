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

    @Test("再認証を求められたら再認証してから失効させる")
    func reauthenticates() async throws {
        let env = TestEnvironment.signedIn()
        let path = "/sessions/\(Fixture.sessionID.uuidString)"
        env.server.stub(
            "DELETE", path, .error(status: 403, code: "reauthentication_required"), .noContent)
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        env.server.stub("POST", "/authentications", json: Fixture.authentication(token: "reauth-token"))

        try await env.run {
            @Dependency(\.revokeSessionUseCase) var useCase
            try await useCase.execute(Fixture.sessionID)
        }

        #expect(env.server.requests("DELETE", path).count == 2)
        #expect(env.sessionToken == "reauth-token")
    }
}
