import Dependencies
import Foundation
import Testing

@testable import Passkey

/// 古典学派のテスト環境。
/// プロセス外の依存 (API サーバー・キーチェーン・OS のパスキー UI・時計) だけをフェイクにし、
/// UseCase / Service / Repository / Gateway はすべて本物の実装を使う。
@MainActor
struct TestEnvironment {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    let server = FakePasskeyServer()
    let keychain: KeychainClient
    let authenticator = FakeAuthenticator()
    let signals = FakeCredentialSignals()
    let clock = TestClock()
    /// セッション切れの通知はテストごとに分ける
    let sessionExpirationBroadcaster = SessionExpirationBroadcaster()

    init(keychain values: [String: String] = [:]) {
        keychain = .inMemory(values)
    }

    /// サインイン済みの端末
    static func signedIn(_ extra: [String: String] = [:]) -> TestEnvironment {
        TestEnvironment(keychain: ["session-token": "old-token"].merging(extra) { $1 })
    }

    var sessionToken: String? { keychain.string("session-token") }

    var storedFlowID: String? { keychain.string("active-flow-id") }

    func run<R>(_ operation: () async throws -> R) async rethrows -> R {
        try await withDependencies {
            $0.keychainClient = keychain
            $0.passkeyAPIClient = .live(serverURL: server.baseURL, session: server.session)
            $0.passkeyAuthorizationGateway = authenticator.gateway
            $0.credentialSignalGateway = signals.gateway
            $0.continuousClock = clock
            $0.date.now = Self.now
            $0.sessionExpirationBroadcaster = sessionExpirationBroadcaster

            $0.sessionRepository = .liveValue
            $0.emailVerificationFlowRepository = .liveValue
            $0.passkeyAPIGateway = .liveValue

            $0.addPasskeyUseCase = .liveValue
            $0.cancelPasskeyRequestUseCase = .liveValue
            $0.changeEmailUseCase = .liveValue
            $0.clearSessionUseCase = .liveValue
            $0.completeRecoveryUseCase = .liveValue
            $0.createAccountUseCase = .liveValue
            $0.deleteAccountUseCase = .liveValue
            $0.deletePasskeyUseCase = .liveValue
            $0.discardEmailVerificationUseCase = .liveValue
            $0.fetchEmailVerificationStatusUseCase = .liveValue
            $0.fetchPasskeysUseCase = .liveValue
            $0.fetchSessionsUseCase = .liveValue
            $0.observeSessionExpirationUseCase = .liveValue
            $0.renamePasskeyUseCase = .liveValue
            $0.restoreSessionUseCase = .liveValue
            $0.revokeOtherSessionsUseCase = .liveValue
            $0.revokeSessionUseCase = .liveValue
            $0.signInWithPasskeyUseCase = .liveValue
            $0.signOutUseCase = .liveValue
            $0.startEmailVerificationUseCase = .liveValue
            $0.verifyEmailLinkUseCase = .liveValue
            $0.verifyRecoveryEmailUseCase = .liveValue
            $0.verifyReauthenticationUseCase = .liveValue
            $0.verifySignUpEmailUseCase = .liveValue
        } operation: {
            try await operation()
        }
    }
}

/// 条件が満たされるまで待つ。ViewModel が内部で起動する Task の完了を待つために使う。
@MainActor
func waitUntil(
    timeout: Duration = .seconds(3),
    sourceLocation: SourceLocation = #_sourceLocation,
    _ condition: () -> Bool
) async {
    let deadline = ContinuousClock.now.advanced(by: timeout)
    while !condition() {
        guard ContinuousClock.now < deadline else {
            Issue.record("条件が満たされないままタイムアウトしました", sourceLocation: sourceLocation)
            return
        }
        try? await Task.sleep(for: .milliseconds(5))
    }
}

/// コールバックの呼び出し回数を数える
@MainActor
final class CallCounter {
    private(set) var count = 0

    func callAsFunction() {
        count += 1
    }
}
