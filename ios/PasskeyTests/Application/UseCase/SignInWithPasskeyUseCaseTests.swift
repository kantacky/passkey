import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("SignInWithPasskeyUseCase")
@MainActor
struct SignInWithPasskeyUseCaseTests {
    @Test("パスキーで認証し、発行されたセッションを保存する")
    func signIn() async throws {
        let env = TestEnvironment()
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        env.server.stub("POST", "/authentications", json: Fixture.authentication())

        try await env.run {
            @Dependency(\.signInWithPasskeyUseCase) var useCase
            try await useCase.execute(.modal)
        }

        #expect(env.sessionToken == "new-token")
        #expect(env.authenticator.assertionPresentations == [.modal])
        #expect(env.authenticator.assertionOptions.first?.rpId == "passkey.kantacky.com")
        let options = try #require(env.server.requests("POST", "/authentications/options").first)
        #expect(options.json?["reauth"] as? Bool == false)
        let assertion = try #require(env.server.requests("POST", "/authentications").first)
        #expect(assertion.json?["id"] as? String == FakeAuthenticator.credentialID)
    }

    @Test("AutoFill の表示方法を認証器に伝える")
    func autoFill() async throws {
        let env = TestEnvironment()
        env.authenticator.setAutoFillAssertionOutcome(.succeed)
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        env.server.stub("POST", "/authentications", json: Fixture.authentication())

        try await env.run {
            @Dependency(\.signInWithPasskeyUseCase) var useCase
            try await useCase.execute(.autoFill)
        }

        #expect(env.authenticator.assertionPresentations == [.autoFill])
    }

    @Test("削除済みのパスキーならパスワード管理アプリに伝えてからエラーを投げる")
    func unknownCredential() async {
        let env = TestEnvironment()
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        env.server.stubError("POST", "/authentications", status: 400, code: "unknown_credential")

        await #expect(throws: APIError.self) {
            try await env.run {
                @Dependency(\.signInWithPasskeyUseCase) var useCase
                try await useCase.execute(.modal)
            }
        }

        #expect(
            env.signals.signals == [
                .unknownCredential(Data(base64URLEncoded: FakeAuthenticator.credentialID)!)
            ])
        #expect(env.sessionToken == nil)
    }

    @Test("その他の認証エラーではパスワード管理アプリに伝えない")
    func otherAuthenticationError() async {
        let env = TestEnvironment()
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        env.server.stubError("POST", "/authentications", status: 400, code: "invalid_challenge")

        await #expect(throws: APIError.self) {
            try await env.run {
                @Dependency(\.signInWithPasskeyUseCase) var useCase
                try await useCase.execute(.modal)
            }
        }

        #expect(env.signals.signals.isEmpty)
    }

    @Test("利用者が取り消すとサーバーに認証を送らない")
    func cancelled() async {
        let env = TestEnvironment()
        env.authenticator.setModalAssertionOutcome(.fail(PasskeyAuthorizationError.cancelled))
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)

        await #expect(throws: PasskeyAuthorizationError.cancelled) {
            try await env.run {
                @Dependency(\.signInWithPasskeyUseCase) var useCase
                try await useCase.execute(.modal)
            }
        }

        #expect(env.server.requests("POST", "/authentications").isEmpty)
    }
}
