import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("VerifyRecoveryEmailUseCase")
@MainActor
struct VerifyRecoveryEmailUseCaseTests {
    static let path = "/email-verifications/\(Fixture.flowID.uuidString)/verify"

    @Test("コードで確認し、回復用のセッションを保存してフローを破棄する")
    func verify() async throws {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        env.server.stub("POST", Self.path, json: Fixture.verifyEmail(token: "recovery-token"))

        try await env.run {
            @Dependency(\.verifyRecoveryEmailUseCase) var useCase
            try await useCase.execute(Fixture.flow, "123456")
        }

        #expect(env.sessionToken == "recovery-token")
        #expect(env.storedFlowID == nil)
    }

    @Test("セッションが発行されなければ missingSessionToken を投げる")
    func missingToken() async {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        env.server.stub("POST", Self.path, json: Fixture.verifyEmail(token: nil))

        await #expect(throws: APIError.missingSessionToken) {
            try await env.run {
                @Dependency(\.verifyRecoveryEmailUseCase) var useCase
                try await useCase.execute(Fixture.flow, "123456")
            }
        }
        #expect(env.sessionToken == nil)
    }

    @Test("コードが誤っていればフローを残してエラーを投げる")
    func invalidCode() async {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        env.server.stubError("POST", Self.path, status: 400, code: "invalid_code")

        await #expect(throws: APIError.self) {
            try await env.run {
                @Dependency(\.verifyRecoveryEmailUseCase) var useCase
                try await useCase.execute(Fixture.flow, "000000")
            }
        }
        #expect(env.storedFlowID == Fixture.flowID.uuidString)
    }
}
