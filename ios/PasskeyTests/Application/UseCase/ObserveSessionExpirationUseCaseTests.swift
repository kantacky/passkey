import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("ObserveSessionExpirationUseCase")
@MainActor
struct ObserveSessionExpirationUseCaseTests {
    @Test("API がセッション切れを返すと通知を受け取れる")
    func observe() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stubError("GET", "/passkeys", status: 401, code: "unauthenticated")

        await env.run {
            @Dependency(\.observeSessionExpirationUseCase) var observe
            @Dependency(\.fetchPasskeysUseCase) var fetchPasskeys
            var expirations = observe.execute().makeAsyncIterator()
            _ = try? await fetchPasskeys.execute()
            let received: Void? = await expirations.next()
            #expect(received != nil)
        }
    }
}
