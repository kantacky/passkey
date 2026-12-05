import Dependencies
import DependenciesMacros
import Foundation
import Security

/// キーチェーンの汎用パスワード項目に文字列を読み書きする
@DependencyClient
nonisolated struct KeychainClient: Sendable {
    var string: @Sendable (_ forAccount: String) -> String?
    var setString: @Sendable (_ value: String, _ forAccount: String) throws -> Void
    var delete: @Sendable (_ forAccount: String) throws -> Void
}

nonisolated extension KeychainClient: DependencyKey {
    static let liveValue: KeychainClient = {
        let impl = KeychainClientImpl()
        return KeychainClient(
            string: impl.string(forAccount:),
            setString: impl.setString(_:forAccount:),
            delete: impl.delete(forAccount:)
        )
    }()

    static var testValue: KeychainClient { .inMemory() }
    static var previewValue: KeychainClient { .inMemory() }
}

nonisolated extension DependencyValues {
    var keychainClient: KeychainClient {
        get { self[KeychainClient.self] }
        set { self[KeychainClient.self] = newValue }
    }
}

private nonisolated struct KeychainClientImpl: Sendable {
    private let service = "com.kantacky.Passkey"

    func string(forAccount account: String) -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
            let data = item as? Data
        else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    func setString(_ value: String, forAccount account: String) throws {
        var query = baseQuery(account: account)
        SecItemDelete(query as CFDictionary)
        query[kSecValueData as String] = Data(value.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    func delete(forAccount account: String) throws {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
