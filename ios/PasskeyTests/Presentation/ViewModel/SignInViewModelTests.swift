import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("SignInViewModel")
@MainActor
struct SignInViewModelTests {
    private func stubSignIn(_ env: TestEnvironment) {
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        env.server.stub("POST", "/authentications", json: Fixture.authentication())
    }

    @Test("サインインボタンでパスキーを選ぶとサインインが完了する")
    func modalSignIn() async {
        let env = TestEnvironment()
        stubSignIn(env)
        let onSignedIn = CallCounter()
        await env.run {
            let viewModel = SignInViewModel(onSignedIn: { onSignedIn() })
            viewModel.send(.signInButtonTapped)
            await waitUntil { onSignedIn.count == 1 }
            #expect(env.sessionToken == "new-token")
            #expect(env.authenticator.assertionPresentations == [.modal])
            await waitUntil { !viewModel.isSigningIn }
            #expect(viewModel.errorMessage == nil)
        }
    }

    @Test("削除済みのパスキーを選ぶと別のパスキーか回復を案内する")
    func unknownCredential() async {
        let env = TestEnvironment()
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        env.server.stubError("POST", "/authentications", status: 400, code: "unknown_credential")
        let onSignedIn = CallCounter()
        await env.run {
            let viewModel = SignInViewModel(onSignedIn: { onSignedIn() })
            viewModel.send(.signInButtonTapped)
            await waitUntil {
                viewModel.errorMessage
                    == "このパスキーは使えません。削除されたパスキーです。別のパスキーを選ぶか、アカウントを回復してください。"
            }
            #expect(onSignedIn.count == 0)
            viewModel.send(.onDisappear)
        }
    }

    @Test("サーバーのエラーコードに応じた文言を表示する", arguments: [
        ("invalid_challenge", "時間切れです。もう一度お試しください。"),
        ("rate_limited", "しばらく待ってから再試行してください。"),
        ("other", "サーバーのメッセージ"),
    ])
    func errorMessages(code: String, expected: String) async {
        let env = TestEnvironment()
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        env.server.stubError(
            "POST", "/authentications", status: 400, code: code, message: "サーバーのメッセージ")
        await env.run {
            let viewModel = SignInViewModel(onSignedIn: {})
            viewModel.send(.signInButtonTapped)
            await waitUntil { viewModel.errorMessage == expected }
            viewModel.send(.onDisappear)
        }
    }

    @Test("API 以外のエラーでは汎用の文言を表示する")
    func genericError() async {
        let env = TestEnvironment()
        env.authenticator.setModalAssertionOutcome(.fail(PasskeyAuthorizationError.invalidOptions))
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        await env.run {
            let viewModel = SignInViewModel(onSignedIn: {})
            viewModel.send(.signInButtonTapped)
            await waitUntil {
                viewModel.errorMessage == "サインインできませんでした。もう一度お試しください。"
            }
            viewModel.send(.onDisappear)
        }
    }

    @Test("パスキーの選択を取り消してもエラーを表示せず、AutoFill を再開する")
    func cancelled() async {
        let env = TestEnvironment()
        env.authenticator.setModalAssertionOutcome(.fail(PasskeyAuthorizationError.cancelled))
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        await env.run {
            let viewModel = SignInViewModel(onSignedIn: {})
            viewModel.send(.signInButtonTapped)
            await waitUntil { env.authenticator.assertionPresentations == [.modal, .autoFill] }
            #expect(viewModel.errorMessage == nil)
            #expect(!viewModel.isSigningIn)
            viewModel.send(.onDisappear)
        }
    }

    @Test("初めて表示するとすぐにパスキーのダイアログを出す")
    func presentsModalOnFirstAppear() async {
        let env = TestEnvironment()
        stubSignIn(env)
        let onSignedIn = CallCounter()
        await env.run {
            let viewModel = SignInViewModel(onSignedIn: { onSignedIn() })
            viewModel.send(.onAppear)
            await waitUntil { onSignedIn.count == 1 }
            #expect(env.authenticator.assertionPresentations == [.modal])
        }
    }

    @Test("自動で出たダイアログを閉じるとエラーを表示せず、AutoFill に切り替える")
    func dismissesModalOnFirstAppear() async {
        let env = TestEnvironment()
        env.authenticator.setModalAssertionOutcome(.fail(PasskeyAuthorizationError.cancelled))
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        await env.run {
            let viewModel = SignInViewModel(onSignedIn: {})
            viewModel.send(.onAppear)
            await waitUntil { env.authenticator.assertionPresentations == [.modal, .autoFill] }
            #expect(viewModel.errorMessage == nil)
            viewModel.send(.onDisappear)
        }
    }

    @Test("2 回目以降の表示では AutoFill でパスキーの候補を出す")
    func startsAutoFill() async {
        let env = TestEnvironment()
        env.authenticator.setModalAssertionOutcome(.fail(PasskeyAuthorizationError.cancelled))
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        await env.run {
            let viewModel = SignInViewModel(onSignedIn: {})
            viewModel.send(.onAppear)
            await waitUntil { env.authenticator.assertionPresentations == [.modal, .autoFill] }
            viewModel.send(.onDisappear)
            viewModel.send(.onAppear)
            await waitUntil { env.authenticator.assertionPresentations == [.modal, .autoFill, .autoFill] }
            viewModel.send(.onDisappear)
        }
    }

    @Test("AutoFill の候補からパスキーを選ぶとサインインが完了する")
    func autoFillSignIn() async {
        let env = TestEnvironment()
        env.authenticator.setModalAssertionOutcome(.fail(PasskeyAuthorizationError.cancelled))
        env.authenticator.setAutoFillAssertionOutcome(.succeed)
        stubSignIn(env)
        let onSignedIn = CallCounter()
        await env.run {
            let viewModel = SignInViewModel(onSignedIn: { onSignedIn() })
            viewModel.send(.onAppear)
            await waitUntil { onSignedIn.count == 1 }
            #expect(env.sessionToken == "new-token")
        }
    }

    @Test("チャレンジが失効する 240 秒ごとに AutoFill のリクエストを取り直す")
    func refreshesAutoFill() async {
        let env = TestEnvironment()
        env.authenticator.setModalAssertionOutcome(.fail(PasskeyAuthorizationError.cancelled))
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        await env.run {
            let viewModel = SignInViewModel(onSignedIn: {})
            viewModel.send(.onAppear)
            await waitUntil { env.authenticator.assertionPresentations.count == 2 }

            await env.clock.advance(by: .seconds(239))
            #expect(env.authenticator.cancelCount == 0)

            await env.clock.advance(by: .seconds(1))
            await waitUntil { env.authenticator.assertionPresentations.count == 3 }
            #expect(env.authenticator.cancelCount == 1)
            viewModel.send(.onDisappear)
        }
    }

    @Test("画面を離れると表示中のパスキーのリクエストを取り消す")
    func stopsAutoFill() async {
        let env = TestEnvironment()
        env.authenticator.setModalAssertionOutcome(.fail(PasskeyAuthorizationError.cancelled))
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        await env.run {
            let viewModel = SignInViewModel(onSignedIn: {})
            viewModel.send(.onAppear)
            await waitUntil { env.authenticator.assertionPresentations.count == 2 }
            viewModel.send(.onDisappear)
            await waitUntil { env.authenticator.cancelCount == 1 }

            await env.clock.advance(by: .seconds(240))
            #expect(env.authenticator.assertionPresentations.count == 2)
        }
    }
}
