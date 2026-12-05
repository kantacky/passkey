import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("SessionRepository")
@MainActor
struct SessionRepositoryTests {
    @Test("保存したセッショントークンを読み出せる")
    func setAndGet() async throws {
        let env = TestEnvironment()
        try await env.run {
            @Dependency(\.sessionRepository) var repository
            #expect(repository.get() == nil)
            try repository.set("token")
            #expect(repository.get() == "token")
        }
        #expect(env.sessionToken == "token")
    }

    @Test("セッショントークンを削除できる")
    func delete() async throws {
        let env = TestEnvironment.signedIn()
        try await env.run {
            @Dependency(\.sessionRepository) var repository
            try repository.delete()
            #expect(repository.get() == nil)
        }
    }
}
