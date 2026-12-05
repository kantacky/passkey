import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("RootViewModel")
@MainActor
struct RootViewModelTests {
    static let verifyPath = "/email-verifications/\(Fixture.flowID.uuidString)/verify"

    static func link(flow: String = Fixture.flowID.uuidString) -> URL {
        URL(string: "https://passkey.kantacky.com/app/verify?flow=\(flow)#token=abc")!
    }

    @Test("起動直後は読み込み中になる")
    func initialState() async {
        let env = TestEnvironment()
        await env.run {
            let viewModel = RootViewModel()
            #expect(viewModel.state == .loading)
            #expect(viewModel.emailLinkMessage == nil)
        }
    }

    @Test("セッションがなければ未サインインの画面にする")
    func unauthenticated() async {
        let env = TestEnvironment()
        await env.run {
            let viewModel = RootViewModel()
            viewModel.send(.onAppear)
            await waitUntil { viewModel.state == .unauthenticated }
        }
    }

    @Test("有効なセッションがあればサインイン済みの画面にする")
    func authenticated() async {
        let env = TestEnvironment.signedIn()
        env.server.stub("GET", "/me", json: Fixture.me())
        await env.run {
            let viewModel = RootViewModel()
            viewModel.send(.onAppear)
            await waitUntil { viewModel.state == .authenticated(Fixture.domainUser) }
        }
    }

    @Test("ユーザー情報を取得できなければ未サインインの画面にする")
    func restoreFailure() async {
        let env = TestEnvironment.signedIn()
        env.server.stubError("GET", "/me", status: 500, code: "internal")
        await env.run {
            let viewModel = RootViewModel()
            viewModel.send(.onAppear)
            await waitUntil { viewModel.state == .unauthenticated }
        }
    }

    @Test("サインインするとユーザー情報を取得してサインイン済みの画面にする")
    func signedIn() async {
        let env = TestEnvironment()
        await env.run {
            let viewModel = RootViewModel()
            viewModel.send(.onAppear)
            await waitUntil { viewModel.state == .unauthenticated }

            try? env.keychain.setString("new-token", "session-token")
            env.server.stub("GET", "/me", json: Fixture.me())
            viewModel.send(.signedIn)
            await waitUntil { viewModel.state == .authenticated(Fixture.domainUser) }
        }
    }

    @Test("サインアウトすると未サインインの画面にする")
    func signedOut() async {
        let env = TestEnvironment.signedIn()
        env.server.stub("GET", "/me", json: Fixture.me())
        await env.run {
            let viewModel = RootViewModel()
            viewModel.send(.onAppear)
            await waitUntil { viewModel.state == .authenticated(Fixture.domainUser) }

            viewModel.send(.signedOut)
            #expect(viewModel.state == .unauthenticated)
        }
    }

    @Test("利用中に API がセッション切れを返すとセッションを破棄して未サインインの画面にする")
    func sessionExpired() async {
        let env = TestEnvironment.signedIn()
        env.server.stub("GET", "/me", json: Fixture.me())
        env.server.stubError("GET", "/passkeys", status: 401, code: "unauthenticated")
        await env.run {
            @Dependency(\.fetchPasskeysUseCase) var fetchPasskeys
            let viewModel = RootViewModel()
            viewModel.send(.onAppear)
            await waitUntil { viewModel.state == .authenticated(Fixture.domainUser) }

            _ = try? await fetchPasskeys.execute()

            await waitUntil { viewModel.state == .unauthenticated }
            #expect(env.sessionToken == nil)
        }
    }

    @Test("メールの確認リンクを開くとセッションを保存してサインイン済みの画面にする")
    func emailLinkSignsIn() async {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        env.server.stub("POST", Self.verifyPath, json: Fixture.verifyEmail())
        env.server.stub("GET", "/me", json: Fixture.me())
        await env.run {
            let viewModel = RootViewModel()
            viewModel.send(.urlOpened(Self.link()))
            await waitUntil { viewModel.state == .authenticated(Fixture.domainUser) }
            #expect(viewModel.emailLinkMessage == nil)
            #expect(env.sessionToken == "new-token")
        }
    }

    @Test("形式が正しくないリンクならコードの入力を案内する")
    func malformedLink() async {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        await env.run {
            let viewModel = RootViewModel()
            viewModel.send(.urlOpened(Self.link(flow: "bad")))
            await waitUntil {
                viewModel.emailLinkMessage
                    == "メールのリンクを解釈できませんでした。メールに記載の 6 桁コードを入力してください。"
            }
        }
    }

    @Test("別の端末で始めたフローのリンクなら始めた画面での入力を案内する")
    func mismatchedLink() async {
        let env = TestEnvironment()
        await env.run {
            let viewModel = RootViewModel()
            viewModel.send(.urlOpened(Self.link()))
            await waitUntil {
                viewModel.emailLinkMessage
                    == "登録を始めた画面で、メールに記載の 6 桁コードを入力してください。"
            }
        }
    }

    @Test("確認がサーバーで失敗したらサーバーのメッセージを表示する")
    func linkServerError() async {
        let env = TestEnvironment(keychain: Fixture.flowKeychain)
        env.server.stubError(
            "POST", Self.verifyPath, status: 400, code: "flow_expired", message: "期限切れです")
        await env.run {
            let viewModel = RootViewModel()
            viewModel.send(.urlOpened(Self.link()))
            await waitUntil { viewModel.emailLinkMessage == "期限切れです" }
        }
    }

    @Test("案内を閉じるとメッセージを消す")
    func dismissAlert() async {
        let env = TestEnvironment()
        await env.run {
            let viewModel = RootViewModel()
            viewModel.send(.urlOpened(Self.link()))
            await waitUntil { viewModel.emailLinkMessage != nil }
            viewModel.send(.emailLinkAlertDismissed)
            #expect(viewModel.emailLinkMessage == nil)
        }
    }
}
