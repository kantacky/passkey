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

    @Test("再認証を求められたらパスキーで再認証してから送り直す")
    func reauthenticates() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub(
            "POST", "/email-verifications",
            .error(status: 403, code: "reauthentication_required"),
            .json(Fixture.startEmailVerification(), status: 202))
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        env.server.stub("POST", "/authentications", json: Fixture.authentication(token: "reauth-token"))

        let flow = try await env.run {
            @Dependency(\.startEmailVerificationUseCase) var useCase
            return try await useCase.execute("new@example.com", .emailChange)
        }

        #expect(flow.id == Fixture.flowID)
        #expect(env.authenticator.assertionPresentations == [.modal])
        let options = try #require(env.server.requests("POST", "/authentications/options").first)
        #expect(options.json?["reauth"] as? Bool == true)
        #expect(env.sessionToken == "reauth-token")
        let retried = try #require(env.server.requests("POST", "/email-verifications").last)
        #expect(retried.header("Authorization") == "Bearer reauth-token")
    }

    @Test("再認証を取り消すとフローを保存せずにエラーを投げる")
    func reauthenticationCancelled() async {
        let env = TestEnvironment.signedIn()
        env.authenticator.setModalAssertionOutcome(.fail(PasskeyAuthorizationError.cancelled))
        env.server.stubError("POST", "/email-verifications", status: 403, code: "reauthentication_required")
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)

        await #expect(throws: PasskeyAuthorizationError.cancelled) {
            try await env.run {
                @Dependency(\.startEmailVerificationUseCase) var useCase
                _ = try await useCase.execute("new@example.com", .emailChange)
            }
        }

        #expect(env.storedFlowID == nil)
        #expect(env.server.requests("POST", "/email-verifications").count == 1)
    }

    @Test("再認証以外のエラーでは再認証せずにエラーを投げる")
    func otherError() async {
        let env = TestEnvironment()
        env.server.stubError("POST", "/email-verifications", status: 400, code: "invalid_request")

        await #expect(throws: APIError.self) {
            try await env.run {
                @Dependency(\.startEmailVerificationUseCase) var useCase
                _ = try await useCase.execute("bad", .signup)
            }
        }

        #expect(env.authenticator.assertionPresentations.isEmpty)
    }
}
