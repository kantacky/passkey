import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("RecoveryViewModel")
@MainActor
struct RecoveryViewModelTests {
    static let verifyPath = "/email-verifications/\(Fixture.flowID.uuidString)/verify"

    private func moveToVerify(_ env: TestEnvironment, _ viewModel: RecoveryViewModel) async {
        env.server.stub(
            "POST", "/email-verifications", status: 202,
            json: Fixture.startEmailVerification())
        viewModel.send(.emailChanged("user@example.com"))
        viewModel.send(.sendButtonTapped)
        await waitUntil { viewModel.step == .verify }
    }

    @Test("メールアドレスを送信すると回復用のコード入力に進む")
    func sendEmail() async throws {
        let env = TestEnvironment()
        await env.run {
            let viewModel = RecoveryViewModel(onSignedIn: {})
            await moveToVerify(env, viewModel)
            #expect(viewModel.flowExpiresAt == TestEnvironment.now.addingTimeInterval(600))
        }
        let request = try #require(env.server.requests("POST", "/email-verifications").first)
        #expect(request.json?["purpose"] as? String == "recovery")
    }

    @Test("確認メールを送信できなければメールアドレスの確認を促す")
    func sendEmailFailure() async {
        let env = TestEnvironment()
        env.server.stubError("POST", "/email-verifications", status: 500, code: "internal")
        await env.run {
            let viewModel = RecoveryViewModel(onSignedIn: {})
            viewModel.send(.resendButtonTapped)
            await waitUntil {
                viewModel.errorMessage
                    == "確認メールを送信できませんでした。メールアドレスを確認して、もう一度お試しください。"
            }
        }
    }

    @Test("正しいコードを入力すると回復用のセッションでサインインする")
    func verify() async {
        let env = TestEnvironment()
        env.server.stub("POST", Self.verifyPath, json: Fixture.verifyEmail(token: "recovery-token"))
        let onSignedIn = CallCounter()
        await env.run {
            let viewModel = RecoveryViewModel(onSignedIn: { onSignedIn() })
            await moveToVerify(env, viewModel)
            viewModel.send(.codeChanged("123456"))
            viewModel.send(.verifyButtonTapped)
            await waitUntil { onSignedIn.count == 1 }
            #expect(env.sessionToken == "recovery-token")
        }
    }

    @Test("コードの確認エラーに応じた文言を表示する", arguments: [
        ("invalid_code", "コードが正しくありません"),
        ("device_mismatch", "登録を始めた画面でコードを入力してください"),
        ("flow_expired", "時間切れです。コードを再送するか、最初からやり直してください。"),
    ])
    func verifyErrors(code: String, expected: String) async {
        let env = TestEnvironment()
        env.server.stubError("POST", Self.verifyPath, status: 400, code: code)
        await env.run {
            let viewModel = RecoveryViewModel(onSignedIn: {})
            await moveToVerify(env, viewModel)
            viewModel.send(.verifyButtonTapped)
            await waitUntil { viewModel.errorMessage == expected }
        }
    }

    @Test("セッションが発行されなければサインイン情報がないことを表示する")
    func verifyWithoutSession() async {
        let env = TestEnvironment()
        env.server.stub("POST", Self.verifyPath, json: Fixture.verifyEmail(token: nil))
        await env.run {
            let viewModel = RecoveryViewModel(onSignedIn: {})
            await moveToVerify(env, viewModel)
            viewModel.send(.verifyButtonTapped)
            await waitUntil { viewModel.errorMessage == "サインイン情報が見つかりません" }
        }
    }

    @Test("最初からやり直すとフローを破棄してメールアドレス入力に戻る")
    func startOver() async {
        let env = TestEnvironment()
        await env.run {
            let viewModel = RecoveryViewModel(onSignedIn: {})
            await moveToVerify(env, viewModel)
            viewModel.send(.startOverButtonTapped)
            #expect(viewModel.step == .email)
            #expect(viewModel.flowExpiresAt == nil)
            #expect(env.storedFlowID == nil)
        }
    }
}
