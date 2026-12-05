import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("FetchPasskeysUseCase")
@MainActor
struct FetchPasskeysUseCaseTests {
    @Test("登録済みのパスキー一覧を取得する")
    func fetch() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("GET", "/passkeys", json: Fixture.passkeys(Fixture.passkey()))

        let passkeys = try await env.run {
            @Dependency(\.fetchPasskeysUseCase) var useCase
            return try await useCase.execute()
        }

        #expect(passkeys == [Fixture.domainPasskey()])
    }
}
