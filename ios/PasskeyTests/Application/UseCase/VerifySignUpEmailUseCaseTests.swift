import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("VerifySignUpEmailUseCase")
@MainActor
struct VerifySignUpEmailUseCaseTests {
    @Test("6 桁コードで確認し、セッションは保存しない")
    func verify() async throws {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        let path = "/email-verifications/\(Fixture.flowID.uuidString)/verify"
        env.server.stub("POST", path, json: Fixture.verifyEmail(token: nil))

        try await env.run {
            @Dependency(\.verifySignUpEmailUseCase) var useCase
            try await useCase.execute(Fixture.flow, "123456")
        }

        let request = try #require(env.server.requests("POST", path).first)
        #expect(request.json?["code"] as? String == "123456")
        #expect(env.sessionToken == nil)
        #expect(env.storedFlowID == Fixture.flowID.uuidString)
    }
}
