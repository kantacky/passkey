import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("PasskeysViewModel")
@MainActor
struct PasskeysViewModelTests {
    @Test("表示するとパスキー一覧を読み込む")
    func load() async {
        let env = TestEnvironment.signedIn()
        env.server.stub("GET", "/passkeys", json: Fixture.passkeys(Fixture.passkey()))
        await env.run {
            let viewModel = PasskeysViewModel()
            await viewModel.send(.onAppear)?.value
            #expect(viewModel.passkeys == [Fixture.domainPasskey()])
            #expect(!viewModel.isLoading)
        }
    }

    @Test("読み込みに失敗するとエラーを表示する")
    func loadFailure() async {
        let env = TestEnvironment.signedIn()
        env.server.stubError("GET", "/passkeys", status: 500, code: "internal")
        await env.run {
            let viewModel = PasskeysViewModel()
            await viewModel.send(.pulledToRefresh)?.value
            #expect(viewModel.errorMessage == "パスキー一覧を読み込めませんでした")
        }
    }

    @Test("パスキーを追加すると一覧を更新し、他のセッションのサインアウトを提案する")
    func add() async {
        let env = TestEnvironment.signedIn()
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        env.server.stub("POST", "/registrations", json: Fixture.registration(token: nil))
        env.server.stub(
            "GET", "/passkeys",
            json: Fixture.passkeys(Fixture.passkey(), Fixture.passkey(id: "bmV3")))
        await env.run {
            let viewModel = PasskeysViewModel()
            await viewModel.send(.addButtonTapped)?.value
            #expect(viewModel.passkeys.map(\.id) == ["Y3JlZC0x", "bmV3"])
            #expect(viewModel.noticeMessage == "パスキーを作成しました。次回からこのパスキーでサインインできます。")
            #expect(viewModel.showsRevokeOtherSessions)
            #expect(!viewModel.isWorking)
        }
    }

    @Test("同期されないパスキーを追加するとこの端末でのみ使えることを伝える")
    func addDeviceBoundPasskey() async {
        let env = TestEnvironment.signedIn()
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        env.server.stub(
            "POST", "/registrations",
            json: Fixture.registration(token: nil, passkey: Fixture.passkey(backupEligible: false)))
        env.server.stub("GET", "/passkeys", json: Fixture.passkeys(Fixture.passkey()))
        await env.run {
            let viewModel = PasskeysViewModel()
            await viewModel.send(.addButtonTapped)?.value
            #expect(
                viewModel.noticeMessage
                    == "パスキーを作成しました。次回からこのパスキーでサインインできます。このパスキーはこの端末（またはセキュリティキー）でのみ使えます。")
        }
    }

    @Test("パスキーの作成を取り消してもエラーを表示しない")
    func addCancelled() async {
        let env = TestEnvironment.signedIn()
        env.authenticator.setRegistrationOutcome(.fail(PasskeyAuthorizationError.cancelled))
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        await env.run {
            let viewModel = PasskeysViewModel()
            await viewModel.send(.addButtonTapped)?.value
            #expect(viewModel.errorMessage == nil)
            #expect(viewModel.noticeMessage == nil)
            #expect(!viewModel.showsRevokeOtherSessions)
        }
    }

    @Test("削除ボタンで確認を出し、取り消すと確認を閉じる")
    func deleteCancelled() async {
        let env = TestEnvironment.signedIn()
        await env.run {
            let viewModel = PasskeysViewModel()
            viewModel.send(.deleteButtonTapped(Fixture.domainPasskey()))
            #expect(viewModel.deletionCandidate == Fixture.domainPasskey())
            viewModel.send(.deleteCancelled)
            #expect(viewModel.deletionCandidate == nil)
        }
        #expect(env.server.allRequests.isEmpty)
    }

    @Test("削除を確定するとパスキーを削除して一覧を更新する")
    func deleteConfirmed() async {
        let env = TestEnvironment.signedIn()
        env.server.stub("DELETE", "/passkeys/Y3JlZC0x", json: Fixture.deletePasskey(remaining: ["b2xk"]))
        env.server.stub("GET", "/me", json: Fixture.me())
        env.server.stub("GET", "/passkeys", json: Fixture.passkeys(Fixture.passkey(id: "b2xk")))
        await env.run {
            let viewModel = PasskeysViewModel()
            viewModel.send(.deleteButtonTapped(Fixture.domainPasskey()))
            await viewModel.send(.deleteConfirmed)?.value
            #expect(viewModel.deletionCandidate == nil)
            #expect(viewModel.passkeys.map(\.id) == ["b2xk"])
            #expect(
                viewModel.noticeMessage
                    == "パスキーを削除しました。このパスキーは今後どの端末でも使えません。端末のパスワード管理からもこのパスキーを削除できます。")
            #expect(viewModel.showsRevokeOtherSessions)
        }
    }

    @Test("操作のエラーに応じた文言を表示する", arguments: [
        ("last_passkey", "別のパスキーを追加してから削除してください"),
        ("recently_recovered", "アカウント回復から 24 時間はこの操作を実行できません"),
        ("other", "サーバーのメッセージ"),
    ])
    func deleteErrors(code: String, expected: String) async {
        let env = TestEnvironment.signedIn()
        env.server.stubError(
            "DELETE", "/passkeys/Y3JlZC0x", status: 409, code: code, message: "サーバーのメッセージ")
        await env.run {
            let viewModel = PasskeysViewModel()
            viewModel.send(.deleteButtonTapped(Fixture.domainPasskey()))
            await viewModel.send(.deleteConfirmed)?.value
            #expect(viewModel.errorMessage == expected)
        }
    }

    @Test("削除の確認を出していなければ削除しない")
    func deleteWithoutCandidate() async {
        let env = TestEnvironment.signedIn()
        await env.run {
            let viewModel = PasskeysViewModel()
            await viewModel.send(.deleteConfirmed)?.value
        }
        #expect(env.server.allRequests.isEmpty)
    }

    @Test("名前の変更を始めると現在の独自の名前を入力欄に入れる")
    func renameStarted() async {
        let env = TestEnvironment.signedIn()
        await env.run {
            let viewModel = PasskeysViewModel()
            viewModel.send(.renameButtonTapped(Fixture.domainPasskey(customName: "仕事用")))
            #expect(viewModel.renameCandidate?.id == "Y3JlZC0x")
            #expect(viewModel.renameText == "仕事用")
            viewModel.send(.renameCancelled)
            #expect(viewModel.renameCandidate == nil)
        }
    }

    @Test("名前を保存すると変更して一覧を更新する")
    func renameSaved() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("PATCH", "/passkeys/Y3JlZC0x", json: Fixture.passkey(customName: "私用"))
        env.server.stub("GET", "/passkeys", json: Fixture.passkeys(Fixture.passkey(customName: "私用")))
        await env.run {
            let viewModel = PasskeysViewModel()
            viewModel.send(.renameButtonTapped(Fixture.domainPasskey()))
            viewModel.send(.renameTextChanged("私用"))
            await viewModel.send(.renameSaveButtonTapped)?.value
            #expect(viewModel.renameCandidate == nil)
            #expect(viewModel.passkeys.first?.customName == "私用")
        }
        let request = try #require(env.server.requests("PATCH", "/passkeys/Y3JlZC0x").first)
        #expect(request.json?["name"] as? String == "私用")
    }

    @Test("名前を変更できなければエラーを表示して入力を残す")
    func renameFailure() async {
        let env = TestEnvironment.signedIn()
        env.server.stubError("PATCH", "/passkeys/Y3JlZC0x", status: 400, code: "invalid_request")
        await env.run {
            let viewModel = PasskeysViewModel()
            viewModel.send(.renameButtonTapped(Fixture.domainPasskey()))
            await viewModel.send(.renameSaveButtonTapped)?.value
            #expect(viewModel.errorMessage == "名前を変更できませんでした")
            #expect(viewModel.renameCandidate != nil)
        }
    }

    @Test("他のセッションをサインアウトすると提案を閉じて完了を伝える")
    func revokeOtherSessions() async {
        let env = TestEnvironment.signedIn()
        env.server.stub("POST", "/sessions/revoke-others", .noContent)
        await env.run {
            let viewModel = PasskeysViewModel()
            await viewModel.send(.revokeOtherSessionsButtonTapped)?.value
            #expect(!viewModel.showsRevokeOtherSessions)
            #expect(viewModel.noticeMessage == "他のセッションをすべてサインアウトしました。")
        }
    }
}
