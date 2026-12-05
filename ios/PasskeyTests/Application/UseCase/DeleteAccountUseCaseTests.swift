import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("DeleteAccountUseCase")
@MainActor
struct DeleteAccountUseCaseTests {
    @Test("アカウントを削除し、端末のセッションとフローを破棄してパスキーがないことを伝える")
    func delete() async throws {
        let env = TestEnvironment.signedIn(Fixture.flowKeychain)
        env.server.stub("DELETE", "/me", .noContent)

        try await env.run {
            @Dependency(\.deleteAccountUseCase) var useCase
            try await useCase.execute("user@example.com", Fixture.userHandle)
        }

        let request = try #require(env.server.requests("DELETE", "/me").first)
        #expect(request.json?["email"] as? String == "user@example.com")
        #expect(env.sessionToken == nil)
        #expect(env.storedFlowID == nil)
        #expect(
            env.signals.signals == [
                .allAcceptedCredentials(userHandle: Fixture.userHandleData, credentialIDs: [])
            ])
    }

    @Test("削除に失敗すればセッションを残す")
    func failure() async {
        let env = TestEnvironment.signedIn()
        env.server.stubError("DELETE", "/me", status: 400, code: "invalid_request")

        await #expect(throws: APIError.self) {
            try await env.run {
                @Dependency(\.deleteAccountUseCase) var useCase
                try await useCase.execute("wrong@example.com", Fixture.userHandle)
            }
        }
        #expect(env.sessionToken == "old-token")
        #expect(env.signals.signals.isEmpty)
    }
}
