import Foundation

nonisolated struct PasskeyCredential: Identifiable, Sendable, Equatable {
    let id: String
    let name: String?
    let providerName: String?
    let customName: String?
    let iconLight: String?
    let iconDark: String?
    let transports: [String]?
    let backupEligible: Bool
    let backupState: Bool
    let alg: Int?
    let createdAt: Date
    let lastUsedAt: Date?
}

nonisolated extension PasskeyCredential {
    /// COSE アルゴリズム識別子の表示名
    var algorithmName: String? {
        guard let alg else { return nil }
        switch alg {
        case -7: return "ES256"
        case -8: return "EdDSA"
        case -257: return "RS256"
        default: return "COSE \(alg)"
        }
    }
}
