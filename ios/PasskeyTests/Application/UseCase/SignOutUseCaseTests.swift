import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("SignOutUseCase")
@MainActor
struct SignOutUseCaseTests {
    @Test("サーバーのセッションを失効させ、端末のセッションを破棄する")
    func signOut() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("DELETE", "/sessions/current", .noContent)

        try await env.run {
            @Dependency(\.signOutUseCase) var useCase
            try await useCase.execute()
        }

        #expect(env.server.requests("DELETE", "/sessions/current").count == 1)
        #expect(env.sessionToken == nil)
    }

    @Test("サーバーでの失効に失敗しても端末のセッションは破棄する")
    func signOutWhenServerFails() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stubError("DELETE", "/sessions/current", status: 500, code: "internal")

        try await env.run {
            @Dependency(\.signOutUseCase) var useCase
            try await useCase.execute()
        }

        #expect(env.sessionToken == nil)
    }
}
