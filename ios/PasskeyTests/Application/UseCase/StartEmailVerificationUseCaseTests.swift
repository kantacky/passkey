import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("StartEmailVerificationUseCase")
@MainActor
struct StartEmailVerificationUseCaseTests {
    @Test("確認メールを送信し、進行中のフローを端末に保存する")
    func start() async throws {
        let env = TestEnvironment()
        env.server.stub(
            "POST", "/email-verifications", status: 202,
            json: Fixture.startEmailVerification())

        let flow = try await env.run {
            @Dependency(\.startEmailVerificationUseCase) var useCase
            return try await useCase.execute("user@example.com", .signup)
        }

        #expect(flow.id == Fixture.flowID)
        #expect(env.storedFlowID == Fixture.flowID.uuidString)
        #expect(env.keychain.string("active-flow-secret") == "flow-secret")
    }

    @Test("失敗するとフローを保存せずにエラーを投げる")
    func otherError() async {
        let env = TestEnvironment()
        env.server.stubError("POST", "/email-verifications", status: 400, code: "invalid_request")

        await #expect(throws: APIError.self) {
            try await env.run {
                @Dependency(\.startEmailVerificationUseCase) var useCase
                _ = try await useCase.execute("bad", .signup)
            }
        }

        #expect(env.storedFlowID == nil)
    }

    @Test("本人確認ではメールアドレスを送らずに確認メールを送信する")
    func reauthentication() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub(
            "POST", "/email-verifications", status: 202,
            json: Fixture.startEmailVerification())

        _ = try await env.run {
            @Dependency(\.startEmailVerificationUseCase) var useCase
            return try await useCase.execute(nil, .reauthentication)
        }

        let request = try #require(env.server.requests("POST", "/email-verifications").first)
        #expect(request.json?["purpose"] as? String == "reauthentication")
        #expect(request.json?["email"] == nil)
        #expect(request.header("Authorization") == "Bearer old-token")
    }
}
