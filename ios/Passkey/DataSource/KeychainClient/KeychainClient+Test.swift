import Foundation
import Synchronization

nonisolated extension KeychainClient {
    /// メモリ上の辞書に読み書きするテストダブル
    static func inMemory(_ initialValues: [String: String] = [:]) -> KeychainClient {
        let storage = InMemoryStorage(initialValues)
        return KeychainClient(
            string: { account in storage.values.withLock { $0[account] } },
            setString: { value, account in storage.values.withLock { $0[account] = value } },
            delete: { account in _ = storage.values.withLock { $0.removeValue(forKey: account) } }
        )
    }
}

private nonisolated final class InMemoryStorage: Sendable {
    let values: Mutex<[String: String]>

    init(_ values: [String: String]) {
        self.values = Mutex(values)
    }
}
