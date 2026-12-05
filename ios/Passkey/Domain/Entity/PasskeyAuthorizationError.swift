import Foundation

nonisolated enum PasskeyAuthorizationError: Error, Equatable {
    case cancelled
    case invalidOptions
    case unexpectedCredential
    case missingAttestationObject
}
