import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("SignUpViewModel")
@MainActor
struct SignUpViewModelTests {
    static let verifyPath = "/email-verifications/\(Fixture.flowID.uuidString)/verify"
    static let statusPath = "/email-verifications/\(Fixture.flowID.uuidString)"

    /// メールアドレスを送信してコード入力の段階まで進める
    private func moveToVerify(_ env: TestEnvironment, _ viewModel: SignUpViewModel) async {
        env.server.stub(
            "POST", "/email-verifications", status: 202,
            json: Fixture.startEmailVerification())
        env.server.stub("GET", Self.statusPath, json: Fixture.flowStatus("pending"))
        viewModel.send(.emailChanged("user@example.com"))
        viewModel.send(.sendButtonTapped)
        await waitUntil { viewModel.step == .verify }
    }

    @Test("メールアドレスを送信するとコード入力に進み、フローの有効期限を表示する")
    func sendEmail() async throws {
        let env = TestEnvironment()
        await env.run {
            let viewModel = SignUpViewModel(onSignedIn: {})
            await moveToVerify(env, viewModel)
            #expect(viewModel.flowExpiresAt == TestEnvironment.now.addingTimeInterval(600))
            #expect(env.storedFlowID == Fixture.flowID.uuidString)
            viewModel.send(.onDisappear)
        }
        let request = try #require(env.server.requests("POST", "/email-verifications").first)
        #expect(request.json?["email"] as? String == "user@example.com")
        #expect(request.json?["purpose"] as? String == "signup")
    }

    @Test("確認メールを送信できなければメールアドレスの確認を促す")
    func sendEmailFailure() async {
        let env = TestEnvironment()
        env.server.stubError("POST", "/email-verifications", status: 400, code: "invalid_request")
        await env.run {
            let viewModel = SignUpViewModel(onSignedIn: {})
            viewModel.send(.sendButtonTapped)
            await waitUntil {
                viewModel.errorMessage
                    == "確認メールを送信できませんでした。メールアドレスを確認して、もう一度お試しください。"
            }
            #expect(viewModel.step == .email)
        }
    }

    @Test("正しいコードを入力するとパスキー作成に進む")
    func verifyCode() async throws {
        let env = TestEnvironment()
        env.server.stub("POST", Self.verifyPath, json: Fixture.verifyEmail(token: nil))
        await env.run {
            let viewModel = SignUpViewModel(onSignedIn: {})
            await moveToVerify(env, viewModel)
            viewModel.send(.codeChanged("123456"))
            viewModel.send(.verifyButtonTapped)
            await waitUntil { viewModel.step == .createPasskey }
        }
        let request = try #require(env.server.requests("POST", Self.verifyPath).first)
        #expect(request.json?["code"] as? String == "123456")
    }

    @Test("コードの確認エラーに応じた文言を表示する", arguments: [
        ("invalid_code", "コードが正しくありません"),
        ("device_mismatch", "登録を始めた画面でコードを入力してください"),
        ("flow_expired", "時間切れです。コードを再送するか、最初からやり直してください。"),
        ("other", "サーバーのメッセージ"),
    ])
    func verifyErrors(code: String, expected: String) async {
        let env = TestEnvironment()
        env.server.stubError(
            "POST", Self.verifyPath, status: 400, code: code, message: "サーバーのメッセージ")
        await env.run {
            let viewModel = SignUpViewModel(onSignedIn: {})
            await moveToVerify(env, viewModel)
            viewModel.send(.verifyButtonTapped)
            await waitUntil { viewModel.errorMessage == expected }
            #expect(viewModel.step == .verify)
            viewModel.send(.onDisappear)
        }
    }

    @Test("別の端末でリンクを開いて確認されると 3 秒ごとの確認でパスキー作成に進む")
    func pollingVerified() async {
        let env = TestEnvironment()
        await env.run {
            let viewModel = SignUpViewModel(onSignedIn: {})
            await moveToVerify(env, viewModel)

            await env.clock.advance(by: .seconds(3))
            await waitUntil { env.server.requests("GET", Self.statusPath).count == 1 }
            #expect(viewModel.step == .verify)

            env.server.stub("GET", Self.statusPath, json: Fixture.flowStatus("verified"))
            await env.clock.advance(by: .seconds(3))
            await waitUntil { viewModel.step == .createPasskey }
        }
    }

    @Test("確認を待つ間にフローが失効すると時間切れを表示する", arguments: ["expired", "consumed"])
    func pollingExpired(status: String) async {
        let env = TestEnvironment()
        await env.run {
            let viewModel = SignUpViewModel(onSignedIn: {})
            await moveToVerify(env, viewModel)
            env.server.stub("GET", Self.statusPath, json: Fixture.flowStatus(status))
            await env.clock.advance(by: .seconds(3))
            await waitUntil {
                viewModel.errorMessage
                    == "時間切れです。コードを再送するか、最初からやり直してください。"
            }
            viewModel.send(.onDisappear)
        }
    }

    @Test("画面を離れると確認状態の取得をやめる")
    func stopsPolling() async {
        let env = TestEnvironment()
        await env.run {
            let viewModel = SignUpViewModel(onSignedIn: {})
            await moveToVerify(env, viewModel)
            viewModel.send(.onDisappear)
            await env.clock.advance(by: .seconds(30))
            #expect(env.server.requests("GET", Self.statusPath).isEmpty)
        }
    }

    @Test("最初からやり直すとフローを破棄してメールアドレス入力に戻る")
    func startOver() async {
        let env = TestEnvironment()
        await env.run {
            let viewModel = SignUpViewModel(onSignedIn: {})
            await moveToVerify(env, viewModel)
            viewModel.send(.codeChanged("123"))
            viewModel.send(.startOverButtonTapped)
            #expect(viewModel.step == .email)
            #expect(viewModel.code == "")
            #expect(viewModel.flowExpiresAt == nil)
            #expect(env.storedFlowID == nil)
        }
    }

    @Test("パスキーを作成するとアカウントができてサインインが完了する")
    func createAccount() async {
        let env = TestEnvironment()
        env.server.stub("POST", Self.verifyPath, json: Fixture.verifyEmail(token: nil))
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        env.server.stub("POST", "/registrations", json: Fixture.registration())
        let onSignedIn = CallCounter()
        await env.run {
            let viewModel = SignUpViewModel(onSignedIn: { onSignedIn() })
            await moveToVerify(env, viewModel)
            viewModel.send(.verifyButtonTapped)
            await waitUntil { viewModel.step == .createPasskey }
            viewModel.send(.createPasskeyButtonTapped)
            await waitUntil { onSignedIn.count == 1 }
            #expect(env.sessionToken == "new-token")
            #expect(env.storedFlowID == nil)
        }
    }

    @Test("パスキー作成のエラーに応じた文言を表示する", arguments: [
        ("credential_exists", "このパスキーは登録済みです。このパスキーでサインインできます。"),
        ("email_taken", "このメールアドレスのアカウントは既にあります。サインインまたはアカウント回復をしてください。"),
        ("invalid_challenge", "時間切れです。もう一度お試しください。"),
        ("flow_expired", "時間切れです。もう一度お試しください。"),
        ("other", "パスキーを作成できませんでした。もう一度お試しください。サインアップにはパスキーが必要です。"),
    ])
    func createAccountErrors(code: String, expected: String) async {
        let env = TestEnvironment()
        env.server.stub("POST", Self.verifyPath, json: Fixture.verifyEmail(token: nil))
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        env.server.stubError("POST", "/registrations", status: 409, code: code)
        await env.run {
            let viewModel = SignUpViewModel(onSignedIn: {})
            await moveToVerify(env, viewModel)
            viewModel.send(.verifyButtonTapped)
            await waitUntil { viewModel.step == .createPasskey }
            viewModel.send(.createPasskeyButtonTapped)
            await waitUntil { viewModel.errorMessage == expected }
        }
    }

    @Test("パスキーの作成を取り消してもエラーを表示しない")
    func createAccountCancelled() async {
        let env = TestEnvironment()
        env.authenticator.setRegistrationOutcome(.fail(PasskeyAuthorizationError.cancelled))
        env.server.stub("POST", Self.verifyPath, json: Fixture.verifyEmail(token: nil))
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        await env.run {
            let viewModel = SignUpViewModel(onSignedIn: {})
            await moveToVerify(env, viewModel)
            viewModel.send(.verifyButtonTapped)
            await waitUntil { viewModel.step == .createPasskey }
            viewModel.send(.createPasskeyButtonTapped)
            await waitUntil { env.authenticator.registrationRequests.count == 1 && !viewModel.isWorking }
            #expect(viewModel.errorMessage == nil)
        }
    }
}
