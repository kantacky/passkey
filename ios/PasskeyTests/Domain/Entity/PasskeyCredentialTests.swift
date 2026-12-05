import Foundation
import Testing

@testable import Passkey

@Suite("PasskeyCredential")
struct PasskeyCredentialTests {
    @Test("COSE アルゴリズム識別子を表示名に変換する", arguments: [
        (-7, "ES256"), (-8, "EdDSA"), (-257, "RS256"), (-35, "COSE -35"),
    ])
    func algorithmName(alg: Int, expected: String) {
        let passkey = PasskeyCredential(
            id: "id", name: nil, providerName: nil, customName: nil, iconLight: nil,
            iconDark: nil, transports: nil, backupEligible: false, backupState: false,
            alg: alg, createdAt: .distantPast, lastUsedAt: nil)
        #expect(passkey.algorithmName == expected)
    }

    @Test("アルゴリズムが不明なら表示名はない")
    func algorithmNameNil() {
        let passkey = PasskeyCredential(
            id: "id", name: nil, providerName: nil, customName: nil, iconLight: nil,
            iconDark: nil, transports: nil, backupEligible: false, backupState: false,
            alg: nil, createdAt: .distantPast, lastUsedAt: nil)
        #expect(passkey.algorithmName == nil)
    }
}
