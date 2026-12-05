import AuthenticationServices
import Dependencies
import DependenciesMacros
import Foundation

/// パスワード管理アプリへのパスキーの状態の通知 (ASCredentialDataManager)
@DependencyClient
nonisolated struct CredentialSignalGateway: Sendable {
    var reportUnknownCredential: @Sendable (_ credentialID: Data) async throws -> Void
    var reportAllAcceptedCredentials:
        @Sendable (_ userHandle: Data, _ acceptedCredentialIDs: [Data]) async throws -> Void
    var reportUserDetailsUpdate:
        @Sendable (_ userHandle: Data, _ newName: String) async throws -> Void
}

nonisolated extension CredentialSignalGateway: DependencyKey {
    static let liveValue: CredentialSignalGateway = {
        let impl = CredentialSignalGatewayImpl()
        return CredentialSignalGateway(
            reportUnknownCredential: impl.reportUnknownCredential,
            reportAllAcceptedCredentials: impl.reportAllAcceptedCredentials,
            reportUserDetailsUpdate: impl.reportUserDetailsUpdate
        )
    }()
}

nonisolated extension DependencyValues {
    var credentialSignalGateway: CredentialSignalGateway {
        get { self[CredentialSignalGateway.self] }
        set { self[CredentialSignalGateway.self] = newValue }
    }
}

private nonisolated struct CredentialSignalGatewayImpl: Sendable {
    private static let relyingPartyIdentifier = "passkey.kantacky.com"

    func reportUnknownCredential(credentialID: Data) async throws {
        try await ASCredentialDataManager().reportUnknownPublicKeyCredential(
            relyingPartyIdentifier: Self.relyingPartyIdentifier,
            credentialID: credentialID
        )
    }

    func reportAllAcceptedCredentials(userHandle: Data, acceptedCredentialIDs: [Data]) async throws
    {
        try await ASCredentialDataManager().reportAllAcceptedPublicKeyCredentials(
            relyingPartyIdentifier: Self.relyingPartyIdentifier,
            userHandle: userHandle,
            acceptedCredentialIDs: acceptedCredentialIDs
        )
    }

    func reportUserDetailsUpdate(userHandle: Data, newName: String) async throws {
        try await ASCredentialDataManager().reportPublicKeyCredentialUpdate(
            relyingPartyIdentifier: Self.relyingPartyIdentifier,
            userHandle: userHandle,
            newName: newName
        )
    }
}
