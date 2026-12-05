import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("CompleteRecoveryUseCase")
@MainActor
struct CompleteRecoveryUseCaseTests {
    @Test("回復用セッションで新しいパスキーを登録し、通常のセッションと既存のパスキーを返す")
    func complete() async throws {
        let env = TestEnvironment(keychain: ["session-token": "recovery-token"])
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        env.server.stub("POST", "/registrations", json: Fixture.registration())
        env.server.stub(
            "GET", "/passkeys",
            json: Fixture.passkeys(Fixture.passkey(), Fixture.passkey(id: "b2xk")))

        let passkeys = try await env.run {
            @Dependency(\.completeRecoveryUseCase) var useCase
            return try await useCase.execute()
        }

        #expect(passkeys.map(\.id) == ["Y3JlZC0x", "b2xk"])
        #expect(env.sessionToken == "new-token")
        let register = try #require(env.server.requests("POST", "/registrations").first)
        #expect(register.header("Authorization") == "Bearer recovery-token")
        let list = try #require(env.server.requests("GET", "/passkeys").first)
        #expect(list.header("Authorization") == "Bearer new-token")
    }

    @Test("パスキー一覧を取得できなくても回復は完了する")
    func passkeysUnavailable() async throws {
        let env = TestEnvironment(keychain: ["session-token": "recovery-token"])
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        env.server.stub("POST", "/registrations", json: Fixture.registration())
        env.server.stubError("GET", "/passkeys", status: 500, code: "internal")

        let passkeys = try await env.run {
            @Dependency(\.completeRecoveryUseCase) var useCase
            return try await useCase.execute()
        }

        #expect(passkeys.isEmpty)
        #expect(env.sessionToken == "new-token")
    }

    @Test("セッションが発行されなければ missingSessionToken を投げる")
    func missingToken() async {
        let env = TestEnvironment(keychain: ["session-token": "recovery-token"])
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        env.server.stub("POST", "/registrations", json: Fixture.registration(token: nil))

        await #expect(throws: APIError.missingSessionToken) {
            try await env.run {
                @Dependency(\.completeRecoveryUseCase) var useCase
                _ = try await useCase.execute()
            }
        }
        #expect(env.sessionToken == "recovery-token")
    }
}
