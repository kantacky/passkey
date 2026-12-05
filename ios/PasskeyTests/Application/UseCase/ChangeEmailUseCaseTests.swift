import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("ChangeEmailUseCase")
@MainActor
struct ChangeEmailUseCaseTests {
    static let path = "/email-verifications/\(Fixture.flowID.uuidString)/verify"

    @Test("コードで確認し、新しいセッションを保存して確認済みのアドレスを返す")
    func change() async throws {
        let env = TestEnvironment.signedIn(Fixture.flowKeychain)
        env.server.stub(
            "POST", Self.path,
            json: Fixture.verifyEmail(token: "changed-token", email: "verified@example.com"))

        let email = try await env.run {
            @Dependency(\.changeEmailUseCase) var useCase
            return try await useCase.execute(
                Fixture.flow, "123456", "new@example.com", Fixture.userHandle)
        }

        #expect(email == "verified@example.com")
        #expect(env.sessionToken == "changed-token")
        #expect(env.storedFlowID == nil)
        #expect(
            env.signals.signals == [
                .userDetailsUpdate(
                    userHandle: Fixture.userHandleData, name: "verified@example.com")
            ])
        let request = try #require(env.server.requests("POST", Self.path).first)
        #expect(request.header("Authorization") == "Bearer old-token")
    }

    @Test("応答にアドレスがなければ入力した新しいアドレスを返す")
    func fallbackToInput() async throws {
        let env = TestEnvironment.signedIn(Fixture.flowKeychain)
        env.server.stub("POST", Self.path, json: Fixture.verifyEmail(token: "changed-token"))

        let email = try await env.run {
            @Dependency(\.changeEmailUseCase) var useCase
            return try await useCase.execute(
                Fixture.flow, "123456", "new@example.com", Fixture.userHandle)
        }

        #expect(email == "new@example.com")
    }

    @Test("セッションが発行されなければ missingSessionToken を投げ、元のセッションを残す")
    func missingToken() async {
        let env = TestEnvironment.signedIn(Fixture.flowKeychain)
        env.server.stub("POST", Self.path, json: Fixture.verifyEmail(token: nil))

        await #expect(throws: APIError.missingSessionToken) {
            try await env.run {
                @Dependency(\.changeEmailUseCase) var useCase
                _ = try await useCase.execute(
                    Fixture.flow, "123456", "new@example.com", Fixture.userHandle)
            }
        }
        #expect(env.sessionToken == "old-token")
        #expect(env.signals.signals.isEmpty)
    }
}
