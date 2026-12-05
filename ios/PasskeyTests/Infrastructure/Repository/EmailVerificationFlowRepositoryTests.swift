import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("EmailVerificationFlowRepository")
@MainActor
struct EmailVerificationFlowRepositoryTests {
    @Test("保存したフローを ID・シークレット・有効期限ごと読み出せる")
    func roundTrip() async throws {
        let env = TestEnvironment()
        try await env.run {
            @Dependency(\.emailVerificationFlowRepository) var repository
            try repository.set(Fixture.flow)
            #expect(repository.get() == Fixture.flow)
        }
    }

    @Test("シークレットがなければフローはないものとする")
    func missingSecret() async {
        let env = TestEnvironment(keychain: ["active-flow-id": Fixture.flowID.uuidString])
        await env.run {
            @Dependency(\.emailVerificationFlowRepository) var repository
            #expect(repository.get() == nil)
        }
    }

    @Test("ID が UUID でなければフローはないものとする")
    func invalidID() async {
        let env = TestEnvironment(keychain: [
            "active-flow-id": "not-a-uuid", "active-flow-secret": "secret",
        ])
        await env.run {
            @Dependency(\.emailVerificationFlowRepository) var repository
            #expect(repository.get() == nil)
        }
    }

    @Test("有効期限が保存されていなければ期限なしとして扱う")
    func missingExpiration() async {
        let env = TestEnvironment(keychain: [
            "active-flow-id": Fixture.flowID.uuidString, "active-flow-secret": "secret",
        ])
        await env.run {
            @Dependency(\.emailVerificationFlowRepository) var repository
            #expect(repository.get()?.expiresAt == .distantFuture)
        }
    }

    @Test("フローを削除するとキーチェーンから全項目が消える")
    func delete() async throws {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        try await env.run {
            @Dependency(\.emailVerificationFlowRepository) var repository
            try repository.delete()
            #expect(repository.get() == nil)
        }
        #expect(env.keychain.string("active-flow-secret") == nil)
        #expect(env.keychain.string("active-flow-expires-at") == nil)
    }
}
