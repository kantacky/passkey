import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("VerifyEmailLinkUseCase")
@MainActor
struct VerifyEmailLinkUseCaseTests {
    static let verifyPath = "/email-verifications/\(Fixture.flowID.uuidString)/verify"

    nonisolated static func link(flow: String = Fixture.flowID.uuidString, fragment: String = "token=abc")
        -> URL
    {
        URL(string: "https://passkey.kantacky.com/app/verify?flow=\(flow)#\(fragment)")!
    }

    @Test("確認リンク以外の URL は処理しない", arguments: [
        "https://passkey.kantacky.com/other?flow=x#token=abc",
        "https://passkey.kantacky.com/app/verify?flow=x",
    ])
    func ignoresOtherURL(url: String) async throws {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)

        let handled = try await env.run {
            @Dependency(\.verifyEmailLinkUseCase) var useCase
            return try await useCase.execute(URL(string: url)!)
        }

        #expect(!handled)
        #expect(env.server.allRequests.isEmpty)
    }

    @Test("フロー ID かトークンが欠けたリンクは malformed とする", arguments: [
        VerifyEmailLinkUseCaseTests.link(flow: "not-a-uuid"),
        VerifyEmailLinkUseCaseTests.link(fragment: "code=123"),
    ])
    func malformed(url: URL) async {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)

        await #expect(throws: EmailLinkError.malformed) {
            try await env.run {
                @Dependency(\.verifyEmailLinkUseCase) var useCase
                _ = try await useCase.execute(url)
            }
        }
    }

    @Test("この端末で始めたフローでなければ flowMismatch とする")
    func flowMismatch() async {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        let otherFlow = "44444444-4444-4444-4444-444444444444"

        await #expect(throws: EmailLinkError.flowMismatch) {
            try await env.run {
                @Dependency(\.verifyEmailLinkUseCase) var useCase
                _ = try await useCase.execute(Self.link(flow: otherFlow))
            }
        }
        #expect(env.server.allRequests.isEmpty)
    }

    @Test("進行中のフローがなければ flowMismatch とする")
    func noFlow() async {
        let env = TestEnvironment()

        await #expect(throws: EmailLinkError.flowMismatch) {
            try await env.run {
                @Dependency(\.verifyEmailLinkUseCase) var useCase
                _ = try await useCase.execute(Self.link())
            }
        }
    }

    @Test("リンクのトークンで確認し、セッションを保存してフローを破棄する")
    func verify() async throws {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        env.server.stub("POST", Self.verifyPath, json: Fixture.verifyEmail())

        let handled = try await env.run {
            @Dependency(\.verifyEmailLinkUseCase) var useCase
            return try await useCase.execute(Self.link())
        }

        #expect(handled)
        #expect(env.sessionToken == "new-token")
        #expect(env.storedFlowID == nil)
        let request = try #require(env.server.requests("POST", Self.verifyPath).first)
        #expect(request.json?["token"] as? String == "abc")
        #expect(request.header("X-Flow-Secret") == "flow-secret")
    }

    @Test("メールアドレスの変更ならパスワード管理アプリに新しいアドレスを伝える")
    func reportsEmailChange() async throws {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        env.server.stub(
            "POST", Self.verifyPath, json: Fixture.verifyEmail(email: "new@example.com"))
        env.server.stub("GET", "/me", json: Fixture.me(email: "new@example.com"))

        _ = try await env.run {
            @Dependency(\.verifyEmailLinkUseCase) var useCase
            return try await useCase.execute(Self.link())
        }

        #expect(
            env.signals.signals == [
                .userDetailsUpdate(userHandle: Fixture.userHandleData, name: "new@example.com")
            ])
    }

    @Test("セッションが発行されない確認 (別端末のサインアップ) ではフローを残す")
    func verifiedWithoutSession() async throws {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        env.server.stub("POST", Self.verifyPath, json: Fixture.verifyEmail(token: nil))

        let handled = try await env.run {
            @Dependency(\.verifyEmailLinkUseCase) var useCase
            return try await useCase.execute(Self.link())
        }

        #expect(!handled)
        #expect(env.storedFlowID == Fixture.flowID.uuidString)
        #expect(env.sessionToken == nil)
    }
}
