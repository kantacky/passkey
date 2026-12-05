import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("AccountViewModel")
@MainActor
struct AccountViewModelTests {
    static let verifyPath = "/email-verifications/\(Fixture.flowID.uuidString)/verify"

    private func moveToVerifying(_ env: TestEnvironment, _ viewModel: AccountViewModel) async {
        env.server.stub(
            "POST", "/email-verifications", status: 202,
            json: Fixture.startEmailVerification())
        viewModel.send(.newEmailChanged("new@example.com"))
        viewModel.send(.sendButtonTapped)
        await waitUntil { viewModel.emailChangeStep == .verifying }
    }

    @Test("現在のメールアドレスを表示する")
    func initialState() async {
        let env = TestEnvironment.signedIn()
        await env.run {
            let viewModel = AccountViewModel(user: Fixture.domainUser, onSignedOut: {})
            #expect(viewModel.currentEmail == "user@example.com")
            #expect(viewModel.emailChangeStep == .inactive)
        }
    }

    @Test("新しいアドレスに確認メールを送るとコード入力に進む")
    func startEmailChange() async throws {
        let env = TestEnvironment.signedIn()
        await env.run {
            let viewModel = AccountViewModel(user: Fixture.domainUser, onSignedOut: {})
            await moveToVerifying(env, viewModel)
        }
        let request = try #require(env.server.requests("POST", "/email-verifications").first)
        #expect(request.json?["purpose"] as? String == "email_change")
    }

    @Test("正しいコードを入力するとメールアドレスを変更して完了を伝える")
    func changeEmail() async {
        let env = TestEnvironment.signedIn()
        env.server.stub(
            "POST", Self.verifyPath,
            json: Fixture.verifyEmail(token: "changed-token", email: "new@example.com"))
        await env.run {
            let viewModel = AccountViewModel(user: Fixture.domainUser, onSignedOut: {})
            await moveToVerifying(env, viewModel)
            viewModel.send(.codeChanged("123456"))
            viewModel.send(.changeEmailButtonTapped)
            await waitUntil { viewModel.emailChangeStep == .completed }
            #expect(viewModel.currentEmail == "new@example.com")
            #expect(viewModel.newEmail == "")
            #expect(viewModel.code == "")
            #expect(viewModel.noticeMessage?.hasPrefix("メールアドレスを変更しました。") == true)
            #expect(env.sessionToken == "changed-token")
        }
    }

    @Test("メールアドレス変更のエラーに応じた文言を表示する", arguments: [
        ("invalid_code", "コードが正しくありません"),
        ("email_taken", "このメールアドレスは既に使われています"),
        ("flow_expired", "時間切れです。最初からやり直してください。"),
        ("other", "サーバーのメッセージ"),
    ])
    func changeEmailErrors(code: String, expected: String) async {
        let env = TestEnvironment.signedIn()
        env.server.stubError(
            "POST", Self.verifyPath, status: 400, code: code, message: "サーバーのメッセージ")
        await env.run {
            let viewModel = AccountViewModel(user: Fixture.domainUser, onSignedOut: {})
            await moveToVerifying(env, viewModel)
            viewModel.send(.changeEmailButtonTapped)
            await waitUntil { viewModel.errorMessage == expected }
            #expect(viewModel.currentEmail == "user@example.com")
        }
    }

    @Test("確認メールを送る前はコードを確認しない")
    func changeEmailWithoutFlow() async {
        let env = TestEnvironment.signedIn()
        await env.run {
            let viewModel = AccountViewModel(user: Fixture.domainUser, onSignedOut: {})
            viewModel.send(.changeEmailButtonTapped)
            await Task.yield()
        }
        #expect(env.server.allRequests.isEmpty)
    }

    @Test("サインアウトするとセッションを破棄して画面に伝える")
    func signOut() async {
        let env = TestEnvironment.signedIn()
        env.server.stub("DELETE", "/sessions/current", .noContent)
        let onSignedOut = CallCounter()
        await env.run {
            let viewModel = AccountViewModel(user: Fixture.domainUser, onSignedOut: { onSignedOut() })
            viewModel.send(.signOutButtonTapped)
            await waitUntil { onSignedOut.count == 1 }
        }
        #expect(env.sessionToken == nil)
    }

    @Test("アカウント削除の確認を取り消すと入力を消す")
    func deleteCancelled() async {
        let env = TestEnvironment.signedIn()
        await env.run {
            let viewModel = AccountViewModel(user: Fixture.domainUser, onSignedOut: {})
            viewModel.send(.deleteAccountButtonTapped)
            #expect(viewModel.showsDeleteConfirmation)
            viewModel.send(.confirmationEmailChanged("user@example.com"))
            viewModel.send(.deleteCancelled)
            #expect(!viewModel.showsDeleteConfirmation)
            #expect(viewModel.confirmationEmail == "")
        }
    }

    @Test("確認用のメールアドレスを入れて削除するとアカウントを削除してサインアウトする")
    func deleteAccount() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("DELETE", "/me", .noContent)
        let onSignedOut = CallCounter()
        await env.run {
            let viewModel = AccountViewModel(user: Fixture.domainUser, onSignedOut: { onSignedOut() })
            viewModel.send(.deleteAccountButtonTapped)
            viewModel.send(.confirmationEmailChanged("user@example.com"))
            viewModel.send(.deleteConfirmed)
            #expect(!viewModel.showsDeleteConfirmation)
            await waitUntil { onSignedOut.count == 1 }
        }
        #expect(env.sessionToken == nil)
        let request = try #require(env.server.requests("DELETE", "/me").first)
        #expect(request.json?["email"] as? String == "user@example.com")
    }

    @Test("アカウント削除のエラーに応じた文言を表示する", arguments: [
        ("recently_recovered", "アカウント回復から 24 時間はこの操作を実行できません"),
        ("invalid_request", "入力内容を確認してください"),
    ])
    func deleteAccountErrors(code: String, expected: String) async {
        let env = TestEnvironment.signedIn()
        env.server.stubError("DELETE", "/me", status: 400, code: code)
        let onSignedOut = CallCounter()
        await env.run {
            let viewModel = AccountViewModel(user: Fixture.domainUser, onSignedOut: { onSignedOut() })
            viewModel.send(.deleteConfirmed)
            await waitUntil { viewModel.errorMessage == expected }
            #expect(onSignedOut.count == 0)
        }
        #expect(env.sessionToken == "old-token")
    }
}
