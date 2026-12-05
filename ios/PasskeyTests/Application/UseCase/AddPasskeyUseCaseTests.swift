import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("AddPasskeyUseCase")
@MainActor
struct AddPasskeyUseCaseTests {
    @Test("セッションでパスキーを登録し、作成したパスキーを返す")
    func add() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        env.server.stub(
            "POST", "/registrations",
            json: Fixture.registration(
                token: nil, passkey: Fixture.passkey(id: "bmV3", backupEligible: false)))

        let passkey = try await env.run {
            @Dependency(\.addPasskeyUseCase) var useCase
            return try await useCase.execute()
        }

        #expect(passkey?.id == "bmV3")
        #expect(passkey?.backupEligible == false)
        #expect(env.sessionToken == "old-token")
    }

    @Test("再認証を求められたら再認証してから登録をやり直す")
    func reauthenticates() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub(
            "POST", "/registrations/options",
            .error(status: 403, code: "reauthentication_required"),
            .json(Fixture.registrationOptions))
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        env.server.stub("POST", "/authentications", json: Fixture.authentication(token: "reauth-token"))
        env.server.stub("POST", "/registrations", json: Fixture.registration(token: nil))

        let passkey = try await env.run {
            @Dependency(\.addPasskeyUseCase) var useCase
            return try await useCase.execute()
        }

        #expect(passkey != nil)
        #expect(env.sessionToken == "reauth-token")
        #expect(env.server.requests("POST", "/registrations/options").count == 2)
        #expect(env.authenticator.registrationRequests.count == 1)
    }
}
