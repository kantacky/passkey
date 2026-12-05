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
}
