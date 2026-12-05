import Foundation

nonisolated struct RegistrationFinishResponse: Sendable, Equatable {
    let sessionToken: String?
    let passkey: PasskeyCredential?
}
