import Foundation

struct RegistrationResponsePayload: nonisolated Encodable, Sendable {
    let clientDataJSON: String
    let attestationObject: String
    let transports: [String]
}
