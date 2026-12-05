import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("RenamePasskeyUseCase")
@MainActor
struct RenamePasskeyUseCaseTests {
    @Test("前後の空白を除いた名前で変更する")
    func rename() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("PATCH", "/passkeys/Y3JlZC0x", json: Fixture.passkey(customName: "仕事用"))

        let passkey = try await env.run {
            @Dependency(\.renamePasskeyUseCase) var useCase
            return try await useCase.execute("Y3JlZC0x", "  仕事用 \n")
        }

        #expect(passkey.customName == "仕事用")
        let request = try #require(env.server.requests("PATCH", "/passkeys/Y3JlZC0x").first)
        #expect(request.json?["name"] as? String == "仕事用")
    }

    @Test("空白だけの名前なら独自の名前を消す")
    func clearName() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("PATCH", "/passkeys/Y3JlZC0x", json: Fixture.passkey())

        _ = try await env.run {
            @Dependency(\.renamePasskeyUseCase) var useCase
            return try await useCase.execute("Y3JlZC0x", "   ")
        }

        let request = try #require(env.server.requests("PATCH", "/passkeys/Y3JlZC0x").first)
        #expect(request.json?["name"] as? String == nil)
    }
}
