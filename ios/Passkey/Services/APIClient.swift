import Foundation
import UIKit

protocol APIClient: Sendable {
    func startEmailVerification(email: String, purpose: VerificationPurpose) async throws
        -> EmailVerificationStartResponse
    func emailVerificationStatus(id: UUID, secret: String) async throws
        -> EmailVerificationStatusResponse
    func verifyEmail(id: UUID, secret: String, request: VerifyEmailRequest, includeSession: Bool)
        async throws -> VerifyEmailResponse
    func registrationOptions(flowSecret: String?) async throws -> RegistrationOptions
    func register(_ request: RegistrationFinishRequest, flowSecret: String?) async throws
        -> RegistrationFinishResponse
    func authenticationOptions(reauth: Bool) async throws -> AuthenticationOptions
    func authenticate(_ request: AssertionFinishRequest) async throws -> SessionResponse
    func me() async throws -> User
    func passkeys() async throws -> [PasskeyCredential]
    func renamePasskey(id: String, name: String?) async throws -> PasskeyCredential
    func deletePasskey(id: String) async throws -> DeletePasskeyResponse
    func sessions() async throws -> [UserSession]
    func signOut() async throws
    func revokeSession(id: UUID) async throws
    func revokeOtherSessions() async throws
    func deleteAccount(email: String) async throws
}
