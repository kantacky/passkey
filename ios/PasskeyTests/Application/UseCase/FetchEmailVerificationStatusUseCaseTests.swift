import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("FetchEmailVerificationStatusUseCase")
@MainActor
struct FetchEmailVerificationStatusUseCaseTests {
    @Test("フローの確認状態を取得する", arguments: [
        ("pending", VerificationStatus.pending), ("verified", .verified),
        ("consumed", .consumed), ("expired", .expired),
    ])
    func status(raw: String, expected: VerificationStatus) async throws {
        let env = TestEnvironment()
        env.server.stub(
            "GET", "/email-verifications/\(Fixture.flowID.uuidString)",
            json: Fixture.flowStatus(raw))

        let status = try await env.run {
            @Dependency(\.fetchEmailVerificationStatusUseCase) var useCase
            return try await useCase.execute(Fixture.flow)
        }

        #expect(status == expected)
    }
}
