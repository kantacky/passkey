import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("FetchSessionsUseCase")
@MainActor
struct FetchSessionsUseCaseTests {
    @Test("サインイン中のセッション一覧を取得する")
    func fetch() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub(
            "GET", "/sessions",
            json: Fixture.sessions(
                Fixture.session(),
                Fixture.session(id: UUID(uuidString: "55555555-5555-5555-5555-555555555555")!, current: false)))

        let sessions = try await env.run {
            @Dependency(\.fetchSessionsUseCase) var useCase
            return try await useCase.execute()
        }

        #expect(sessions.map(\.current) == [true, false])
    }
}
