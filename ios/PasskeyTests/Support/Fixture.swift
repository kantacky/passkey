import Foundation

@testable import Passkey

/// サーバーの応答 JSON とテストデータ
nonisolated enum Fixture {
    static let userID = "33333333-3333-3333-3333-333333333333"
    static let flowID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    static let sessionID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    /// base64url の "AAEC" = [0, 1, 2]
    static let userHandle = "AAEC"
    static let userHandleData = Data([0, 1, 2])

    static let flow = EmailVerificationFlow(
        id: flowID, secret: "flow-secret", expiresAt: Date(timeIntervalSince1970: 1_800_000_600))

    /// キーチェーンに保存された進行中のフロー
    static var flowKeychain: [String: String] {
        [
            "active-flow-id": flowID.uuidString,
            "active-flow-secret": "flow-secret",
            "active-flow-expires-at": "1800000600.0",
        ]
    }

    static func user(email: String = "user@example.com") -> String {
        #"{"id":"\#(userID)","email":"\#(email)","userHandle":"\#(userHandle)"}"#
    }

    static func me(email: String = "user@example.com", kind: String = "normal") -> String {
        #"{"id":"\#(userID)","email":"\#(email)","userHandle":"\#(userHandle)","kind":"\#(kind)"}"#
    }

    static func passkey(
        id: String = "Y3JlZC0x", name: String = "iCloud キーチェーン", customName: String? = nil,
        backupEligible: Bool = true
    ) -> String {
        let custom = customName.map { #","customName":"\#($0)""# } ?? ""
        return #"""
            {"id":"\#(id)","name":"\#(name)"\#(custom),"createdAt":"2027-01-15T09:00:00Z","backupEligible":\#(backupEligible),"backupState":\#(backupEligible),"alg":-7,"transports":["internal"]}
            """#
    }

    static func passkeys(_ items: String...) -> String {
        #"{"passkeys":[\#(items.joined(separator: ","))]}"#
    }

    static func session(id: UUID = sessionID, current: Bool = true) -> String {
        #"""
        {"id":"\#(id.uuidString)","deviceLabel":"iPhone","createdAt":"2027-01-15T09:00:00Z","lastSeenAt":"2027-01-16T09:00:00.500Z","isCurrent":\#(current)}
        """#
    }

    static func sessions(_ items: String...) -> String {
        #"{"sessions":[\#(items.joined(separator: ","))]}"#
    }

    static let registrationOptions = #"""
        {"challenge":"AAEC","rp":{"id":"passkey.kantacky.com","name":"Passkey"},"user":{"id":"AAEC","name":"user@example.com","displayName":"user@example.com"},"pubKeyCredParams":[{"type":"public-key","alg":-7}],"attestation":"none","excludeCredentials":[{"type":"public-key","id":"ZXhpc3Q"}]}
        """#

    static func registration(token: String? = "new-token", passkey: String = passkey()) -> String {
        let tokenField = token.map { #","token":"\#($0)""# } ?? ""
        return #"{"user":\#(user()),"passkey":\#(passkey)\#(tokenField)}"#
    }

    static let authenticationOptions = #"{"challenge":"AAEC","rpId":"passkey.kantacky.com"}"#

    static func authentication(token: String? = "new-token") -> String {
        let tokenField = token.map { #","token":"\#($0)""# } ?? ""
        return #"{"user":\#(user()),"reauthenticated":false\#(tokenField)}"#
    }

    static func startEmailVerification(secret: String? = "flow-secret") -> String {
        let secretField = secret.map { #","secret":"\#($0)""# } ?? ""
        return #"{"id":"\#(flowID.uuidString)","status":"pending"\#(secretField)}"#
    }

    static func flowStatus(_ status: String) -> String {
        #"{"id":"\#(flowID.uuidString)","status":"\#(status)"}"#
    }

    static func verifyEmail(token: String? = "new-token", email: String? = nil) -> String {
        let tokenField = token.map { #","token":"\#($0)""# } ?? ""
        let emailField = email.map { #","email":"\#($0)""# } ?? ""
        return #"{"status":"verified"\#(tokenField)\#(emailField)}"#
    }

    static func deletePasskey(remaining: [String]) -> String {
        let ids = remaining.map { #""\#($0)""# }.joined(separator: ",")
        return #"{"allAcceptedCredentialIds":[\#(ids)]}"#
    }

    static let domainUser = User(
        id: UUID(uuidString: userID)!, email: "user@example.com", userHandle: userHandle,
        kind: .normal, recoveredAt: nil)

    static let domainSession = UserSession(
        id: sessionID, deviceLabel: "iPhone",
        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
        lastSeenAt: Date(timeIntervalSince1970: 1_800_000_000), current: true)

    static func domainPasskey(id: String = "Y3JlZC0x", customName: String? = nil)
        -> PasskeyCredential
    {
        PasskeyCredential(
            id: id, name: "iCloud キーチェーン", providerName: nil, customName: customName,
            iconLight: nil, iconDark: nil, transports: ["internal"], backupEligible: true,
            backupState: true, alg: -7, createdAt: Date(timeIntervalSince1970: 1_800_003_600),
            lastUsedAt: nil)
    }
}
