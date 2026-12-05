import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("RestoreSessionUseCase")
@MainActor
struct RestoreSessionUseCaseTests {
    @Test("セッションがなければサーバーに問い合わせずに未サインインとする")
    func noSession() async throws {
        let env = TestEnvironment()

        let user = try await env.run {
            @Dependency(\.restoreSessionUseCase) var useCase
            return try await useCase.execute()
        }

        #expect(user == nil)
        #expect(env.server.allRequests.isEmpty)
    }

    @Test("有効なセッションがあればユーザー情報を返す")
    func validSession() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("GET", "/me", json: Fixture.me())

        let user = try await env.run {
            @Dependency(\.restoreSessionUseCase) var useCase
            return try await useCase.execute()
        }

        #expect(user == Fixture.domainUser)
    }

    @Test("セッションが失効していれば破棄して未サインインとする")
    func expiredSession() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stubError("GET", "/me", status: 401, code: "unauthenticated")

        let user = try await env.run {
            @Dependency(\.restoreSessionUseCase) var useCase
            return try await useCase.execute()
        }

        #expect(user == nil)
        #expect(env.sessionToken == nil)
    }

    @Test("セッション切れ以外のエラーではセッションを残してエラーを投げる")
    func serverError() async {
        let env = TestEnvironment.signedIn()
        env.server.stubError("GET", "/me", status: 500, code: "internal")

        await #expect(throws: APIError.self) {
            try await env.run {
                @Dependency(\.restoreSessionUseCase) var useCase
                _ = try await useCase.execute()
            }
        }
        #expect(env.sessionToken == "old-token")
    }
}
