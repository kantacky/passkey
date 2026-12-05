import Foundation
import Synchronization

@testable import Passkey

/// OS のパスキー UI (認証器) のフェイク。プロセス外の依存なので差し替える。
nonisolated final class FakeAuthenticator: Sendable {
    enum Outcome: Sendable {
        case succeed
        case fail(any Error)
        /// 利用者が操作するまで待ち続ける (AutoFill の既定の振る舞い)
        case waitUntilCancelled
    }

    struct State {
        var registrationOutcome = Outcome.succeed
        var modalAssertionOutcome = Outcome.succeed
        var autoFillAssertionOutcome = Outcome.waitUntilCancelled
        var registrationRequests: [RegistrationOptions] = []
        var assertionRequests: [(options: AuthenticationOptions, presentation: AssertionPresentation)] = []
        var cancelCount = 0
    }

    static let credentialID = "Y3JlZC0x"

    let state = Mutex(State())

    var registrationRequests: [RegistrationOptions] { state.withLock { $0.registrationRequests } }
    var assertionPresentations: [AssertionPresentation] {
        state.withLock { $0.assertionRequests.map(\.presentation) }
    }
    var assertionOptions: [AuthenticationOptions] {
        state.withLock { $0.assertionRequests.map(\.options) }
    }
    var cancelCount: Int { state.withLock { $0.cancelCount } }

    func setRegistrationOutcome(_ outcome: Outcome) {
        state.withLock { $0.registrationOutcome = outcome }
    }

    func setModalAssertionOutcome(_ outcome: Outcome) {
        state.withLock { $0.modalAssertionOutcome = outcome }
    }

    func setAutoFillAssertionOutcome(_ outcome: Outcome) {
        state.withLock { $0.autoFillAssertionOutcome = outcome }
    }

    var gateway: PasskeyAuthorizationGateway {
        PasskeyAuthorizationGateway(
            createPasskey: { options in
                let outcome = self.state.withLock {
                    $0.registrationRequests.append(options)
                    return $0.registrationOutcome
                }
                try await Self.resolve(outcome)
                return RegistrationFinishRequest(
                    id: Self.credentialID,
                    rawId: Self.credentialID,
                    type: "public-key",
                    response: RegistrationResponsePayload(
                        clientDataJSON: "Y2xpZW50", attestationObject: "YXR0", transports: [])
                )
            },
            assertPasskey: { options, presentation in
                let outcome = self.state.withLock {
                    $0.assertionRequests.append((options, presentation))
                    return presentation == .modal
                        ? $0.modalAssertionOutcome : $0.autoFillAssertionOutcome
                }
                try await Self.resolve(outcome)
                return AssertionFinishRequest(
                    id: Self.credentialID,
                    rawId: Self.credentialID,
                    type: "public-key",
                    response: AssertionResponsePayload(
                        clientDataJSON: "Y2xpZW50", authenticatorData: "YXV0aA",
                        signature: "c2ln", userHandle: "AAEC")
                )
            },
            cancel: {
                self.state.withLock { $0.cancelCount += 1 }
            }
        )
    }

    private static func resolve(_ outcome: Outcome) async throws {
        switch outcome {
        case .succeed:
            return
        case .fail(let error):
            throw error
        case .waitUntilCancelled:
            while true {
                try await Task.sleep(for: .seconds(3600))
            }
        }
    }
}

/// パスワード管理アプリへの通知 (OS の機能) を記録するフェイク
nonisolated final class FakeCredentialSignals: Sendable {
    enum Signal: Equatable, Sendable {
        case unknownCredential(Data)
        case allAcceptedCredentials(userHandle: Data, credentialIDs: [Data])
        case userDetailsUpdate(userHandle: Data, name: String)
    }

    private let recorded = Mutex<[Signal]>([])

    var signals: [Signal] { recorded.withLock { $0 } }

    var gateway: CredentialSignalGateway {
        CredentialSignalGateway(
            reportUnknownCredential: { id in
                self.recorded.withLock { $0.append(.unknownCredential(id)) }
            },
            reportAllAcceptedCredentials: { userHandle, ids in
                self.recorded.withLock {
                    $0.append(.allAcceptedCredentials(userHandle: userHandle, credentialIDs: ids))
                }
            },
            reportUserDetailsUpdate: { userHandle, name in
                self.recorded.withLock {
                    $0.append(.userDetailsUpdate(userHandle: userHandle, name: name))
                }
            }
        )
    }
}
