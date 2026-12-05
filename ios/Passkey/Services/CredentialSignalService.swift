import AuthenticationServices
import Foundation

protocol CredentialSignalService: Sendable {
    func reportUnknownCredential(credentialID: Data) async throws
    func reportAllAcceptedCredentials(userHandle: Data, acceptedCredentialIDs: [Data]) async throws
    func reportUserDetailsUpdate(userHandle: Data, newName: String) async throws
}
