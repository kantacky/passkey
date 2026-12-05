#if DEBUG
    import Dependencies
    import Foundation

    /// UI テストの起動条件。環境変数 `UI_TEST_SCENARIO` などで指定する。
    nonisolated struct UITestScenario: Sendable {
        enum Account: String, Sendable {
            /// アカウントがない
            case none
            /// アカウントはあるがサインインしていない
            case registered
            /// サインイン済み (パスキー 2 つ・セッション 2 つ)
            case signedIn
            /// サインイン済みでパスキーが 1 つだけ
            case signedInWithOnePasskey
        }

        let account: Account
        /// OS のパスキー UI で利用者が取り消す
        let cancelsPasskey: Bool

        static func fromEnvironment() -> UITestScenario? {
            let environment = ProcessInfo.processInfo.environment
            guard let raw = environment["UI_TEST_SCENARIO"] else { return nil }
            return UITestScenario(
                account: Account(rawValue: raw) ?? .none,
                cancelsPasskey: environment["UI_TEST_CANCELS_PASSKEY"] == "1"
            )
        }

        /// プロセス外の依存をフェイクに差し替える
        func prepare(_ dependencies: inout DependencyValues) {
            let backend = FakePasskeyBackend(account: account)
            dependencies.passkeyAPIClient = .live(
                serverURL: FakePasskeyBackend.baseURL, session: backend.session)
            dependencies.keychainClient = .inMemory(
                account == .signedIn || account == .signedInWithOnePasskey
                    ? ["session-token": FakePasskeyBackend.initialToken] : [:])
            dependencies.passkeyAuthorizationGateway = .uiTest(cancels: cancelsPasskey)
            dependencies.credentialSignalGateway = CredentialSignalGateway(
                reportUnknownCredential: { _ in },
                reportAllAcceptedCredentials: { _, _ in },
                reportUserDetailsUpdate: { _, _ in }
            )
        }
    }

    nonisolated extension PasskeyAuthorizationGateway {
        /// 利用者がすぐにパスキーを選ぶ (または取り消す) 認証器
        ///
        /// サインイン画面を開いたときに自動で出るダイアログは、利用者が閉じたものとして扱う
        static func uiTest(cancels: Bool) -> PasskeyAuthorizationGateway {
            let hasDismissedInitialModal = LockIsolated(false)
            return PasskeyAuthorizationGateway(
                createPasskey: { _ in
                    if cancels { throw PasskeyAuthorizationError.cancelled }
                    let id = Data(UUID().uuidString.utf8).base64URLEncodedString
                    return RegistrationFinishRequest(
                        id: id, rawId: id, type: "public-key",
                        response: RegistrationResponsePayload(
                            clientDataJSON: "", attestationObject: "", transports: []))
                },
                assertPasskey: { _, presentation in
                    // AutoFill はキーボードの候補を選ぶまで待ち続ける
                    if presentation == .autoFill {
                        while true { try await Task.sleep(for: .seconds(3600)) }
                    }
                    let isInitialModal = hasDismissedInitialModal.withValue { dismissed in
                        defer { dismissed = true }
                        return !dismissed
                    }
                    if isInitialModal || cancels { throw PasskeyAuthorizationError.cancelled }
                    return AssertionFinishRequest(
                        id: "ui-test", rawId: "ui-test", type: "public-key",
                        response: AssertionResponsePayload(
                            clientDataJSON: "", authenticatorData: "", signature: "",
                            userHandle: ""))
                },
                cancel: {}
            )
        }
    }
#endif
