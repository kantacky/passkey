import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("DeletePasskeyUseCase")
@MainActor
struct DeletePasskeyUseCaseTests {
    @Test("パスキーを削除し、残っているパスキーをパスワード管理アプリに伝える")
    func delete() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub(
            "DELETE", "/passkeys/Y3JlZC0x", json: Fixture.deletePasskey(remaining: ["Y3JlZC0y"]))
        env.server.stub("GET", "/me", json: Fixture.me())

        try await env.run {
            @Dependency(\.deletePasskeyUseCase) var useCase
            try await useCase.execute("Y3JlZC0x")
        }

        #expect(
            env.signals.signals == [
                .allAcceptedCredentials(
                    userHandle: Fixture.userHandleData,
                    credentialIDs: [Data(base64URLEncoded: "Y3JlZC0y")!])
            ])
    }

    @Test("ユーザー情報を取得できなくても削除は成功する")
    func meUnavailable() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("DELETE", "/passkeys/Y3JlZC0x", json: Fixture.deletePasskey(remaining: []))
        env.server.stubError("GET", "/me", status: 500, code: "internal")

        try await env.run {
            @Dependency(\.deletePasskeyUseCase) var useCase
            try await useCase.execute("Y3JlZC0x")
        }

        #expect(env.signals.signals.isEmpty)
    }

    @Test("最後のパスキーは削除できずエラーを投げる")
    func lastPasskey() async {
        let env = TestEnvironment.signedIn()
        env.server.stubError("DELETE", "/passkeys/Y3JlZC0x", status: 409, code: "last_passkey")

        await #expect(throws: APIError.self) {
            try await env.run {
                @Dependency(\.deletePasskeyUseCase) var useCase
                try await useCase.execute("Y3JlZC0x")
            }
        }
        #expect(env.signals.signals.isEmpty)
    }
}
