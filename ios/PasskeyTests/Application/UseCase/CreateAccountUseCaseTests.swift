import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("CreateAccountUseCase")
@MainActor
struct CreateAccountUseCaseTests {
    @Test("フローのシークレットでパスキーを登録し、セッションを保存してフローを破棄する")
    func create() async throws {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        env.server.stub("POST", "/registrations", json: Fixture.registration())

        try await env.run {
            @Dependency(\.createAccountUseCase) var useCase
            try await useCase.execute(Fixture.flow)
        }

        #expect(env.sessionToken == "new-token")
        #expect(env.storedFlowID == nil)
        #expect(env.authenticator.registrationRequests.first?.user.name == "user@example.com")
        let register = try #require(env.server.requests("POST", "/registrations").first)
        #expect(register.header("X-Flow-Secret") == "flow-secret")
        #expect(register.json?["id"] as? String == FakeAuthenticator.credentialID)
    }

    @Test("セッションが発行されなければフローを残して missingSessionToken を投げる")
    func missingToken() async {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        env.server.stub("POST", "/registrations", json: Fixture.registration(token: nil))

        await #expect(throws: APIError.missingSessionToken) {
            try await env.run {
                @Dependency(\.createAccountUseCase) var useCase
                try await useCase.execute(Fixture.flow)
            }
        }
        #expect(env.storedFlowID == Fixture.flowID.uuidString)
    }

    @Test("パスキーの作成を取り消すとサーバーに登録しない")
    func cancelled() async {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        env.authenticator.setRegistrationOutcome(.fail(PasskeyAuthorizationError.cancelled))
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)

        await #expect(throws: PasskeyAuthorizationError.cancelled) {
            try await env.run {
                @Dependency(\.createAccountUseCase) var useCase
                try await useCase.execute(Fixture.flow)
            }
        }
        #expect(env.server.requests("POST", "/registrations").isEmpty)
    }
}
