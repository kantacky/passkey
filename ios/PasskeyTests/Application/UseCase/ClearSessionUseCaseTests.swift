import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("ClearSessionUseCase")
@MainActor
struct ClearSessionUseCaseTests {
    @Test("サーバーに問い合わせずに端末のセッションを破棄する")
    func clear() async throws {
        let env = TestEnvironment.signedIn()

        try await env.run {
            @Dependency(\.clearSessionUseCase) var useCase
            try useCase.execute()
        }

        #expect(env.sessionToken == nil)
        #expect(env.server.allRequests.isEmpty)
    }
}
