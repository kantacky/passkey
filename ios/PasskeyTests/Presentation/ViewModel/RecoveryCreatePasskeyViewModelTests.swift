import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("RecoveryCreatePasskeyViewModel")
@MainActor
struct RecoveryCreatePasskeyViewModelTests {
    @Test("新しいパスキーを作成すると回復が完了し、既存のパスキーを表示する")
    func complete() async {
        let env = TestEnvironment(keychain: ["session-token": "recovery-token"])
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        env.server.stub("POST", "/registrations", json: Fixture.registration())
        env.server.stub("GET", "/passkeys", json: Fixture.passkeys(Fixture.passkey()))
        await env.run {
            let viewModel = RecoveryCreatePasskeyViewModel(onCompleted: {})
            viewModel.send(.createPasskeyButtonTapped)
            await waitUntil { viewModel.isCompleted }
            #expect(viewModel.existingPasskeys.map(\.id) == ["Y3JlZC0x"])
            #expect(env.sessionToken == "new-token")
        }
    }

    @Test("パスキーを作成できなければ回復に必要なことを表示する")
    func failure() async {
        let env = TestEnvironment(keychain: ["session-token": "recovery-token"])
        env.server.stubError("POST", "/registrations/options", status: 500, code: "internal")
        await env.run {
            let viewModel = RecoveryCreatePasskeyViewModel(onCompleted: {})
            viewModel.send(.createPasskeyButtonTapped)
            await waitUntil {
                viewModel.errorMessage
                    == "パスキーを作成できませんでした。もう一度お試しください。回復を完了するには新しいパスキーが必要です。"
            }
            #expect(!viewModel.isCompleted)
        }
    }

    @Test("パスキーの作成を取り消してもエラーを表示しない")
    func cancelled() async {
        let env = TestEnvironment(keychain: ["session-token": "recovery-token"])
        env.authenticator.setRegistrationOutcome(.fail(PasskeyAuthorizationError.cancelled))
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)
        await env.run {
            let viewModel = RecoveryCreatePasskeyViewModel(onCompleted: {})
            viewModel.send(.createPasskeyButtonTapped)
            await waitUntil { env.authenticator.registrationRequests.count == 1 && !viewModel.isWorking }
            #expect(viewModel.errorMessage == nil)
            #expect(!viewModel.isCompleted)
        }
    }

    @Test("続けるボタンで回復を終える")
    func continueTapped() async {
        let env = TestEnvironment()
        let onCompleted = CallCounter()
        await env.run {
            let viewModel = RecoveryCreatePasskeyViewModel(onCompleted: { onCompleted() })
            viewModel.send(.continueButtonTapped)
            #expect(onCompleted.count == 1)
        }
    }
}
