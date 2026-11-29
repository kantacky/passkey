public import AsyncHTTPClient
public import Foundation
import NIOCore
import NIOHTTP1

/// A value bound to or read from a D1 (SQLite) statement.
public enum D1Value: Sendable, Equatable {
    case null
    case integer(Int64)
    case real(Double)
    case text(String)
    case blob(Data)
}

public struct D1Statement: Sendable {
    public var sql: String
    public var params: [D1Value]

    public init(_ sql: String, _ params: [D1Value] = []) {
        self.sql = sql
        self.params = params
    }
}

public typealias D1Row = [String: D1Value]

public struct D1Result: Sendable {
    public var rows: [D1Row]
    public var changes: Int

    public init(rows: [D1Row], changes: Int) {
        self.rows = rows
        self.changes = changes
    }
}

public struct D1Error: Error, CustomStringConvertible, Sendable {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var description: String { "D1Error(\(message))" }

    /// Name of the `tx_guard` CHECK constraint that aborted a batch, if any.
    public var guardReason: String? {
        for reason in ["flow_unavailable", "session_unavailable", "email_taken", "credential_exists"]
        where message.contains("CHECK constraint failed: \(reason)") {
            return reason
        }
        return nil
    }

    public func isUniqueViolation(on column: String? = nil) -> Bool {
        guard message.contains("UNIQUE constraint failed") || message.contains("PRIMARY KEY") else { return false }
        guard let column else { return true }
        return message.contains(column)
    }
}

/// Executes statements as one atomic batch (D1 `batch()` semantics: sequential, all-or-nothing).
public protocol D1Executor: Sendable {
    func batch(_ statements: [D1Statement]) async throws -> [D1Result]
}

/// Talks to the Worker's outbound handler, which forwards the batch to the D1 binding.
public struct HTTPD1Executor: D1Executor {
    private let endpoint: String
    private let client: HTTPClient

    public init(endpoint: String, client: HTTPClient = .shared) {
        self.endpoint = endpoint
        self.client = client
    }

    public func batch(_ statements: [D1Statement]) async throws -> [D1Result] {
        var request = HTTPClientRequest(url: endpoint)
        request.method = .POST
        request.headers.add(name: "content-type", value: "application/json")
        request.body = .bytes(try JSONEncoder().encode(BatchRequest(statements: statements.map {
            .init(sql: $0.sql, params: $0.params)
        })))
        let response = try await client.execute(request, timeout: .seconds(15))
        let body = Data(try await response.body.collect(upTo: 16 * 1024 * 1024).readableBytesView)
        guard (200..<300).contains(Int(response.status.code)) else {
            let message = (try? JSONDecoder().decode(ErrorResponse.self, from: body))?.error
            throw D1Error(message ?? "http \(response.status.code)")
        }
        let decoded = try JSONDecoder().decode(BatchResponse.self, from: body)
        guard decoded.results.count == statements.count else { throw D1Error("malformed response") }
        return decoded.results.map { D1Result(rows: $0.rows, changes: $0.changes) }
    }

    private struct BatchRequest: Encodable {
        struct Statement: Encodable {
            var sql: String
            var params: [D1Value]
        }
        var statements: [Statement]
    }

    private struct BatchResponse: Decodable {
        struct Result: Decodable {
            var rows: [D1Row]
            var changes: Int
        }
        var results: [Result]
    }

    private struct ErrorResponse: Decodable {
        var error: String
    }
}

/// Wire format shared with `web/worker/bindings.ts`: BLOBs travel as `{"blob": "<base64>"}`.
extension D1Value: Codable {
    private struct Blob: Codable { var blob: String }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Int64.self) {
            self = .integer(value)
        } else if let value = try? container.decode(Double.self) {
            self = .real(value)
        } else if let value = try? container.decode(String.self) {
            self = .text(value)
        } else if let value = try? container.decode(Blob.self), let data = Data(base64Encoded: value.blob) {
            self = .blob(data)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "unsupported D1 value")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .integer(let value): try container.encode(value)
        case .real(let value): try container.encode(value)
        case .text(let value): try container.encode(value)
        case .blob(let value): try container.encode(Blob(blob: value.base64EncodedString()))
        }
    }
}

// MARK: - Bind / read helpers

extension D1Value {
    static func uuid(_ value: UUID?) -> D1Value { value.map { .text($0.uuidString.lowercased()) } ?? .null }
    static func date(_ value: Date?) -> D1Value { value.map { .integer(Int64(($0.timeIntervalSince1970 * 1000).rounded())) } ?? .null }
    static func bool(_ value: Bool) -> D1Value { .integer(value ? 1 : 0) }
    static func data(_ value: Data?) -> D1Value { value.map { .blob($0) } ?? .null }
    static func string(_ value: String?) -> D1Value { value.map { .text($0) } ?? .null }
}

extension D1Row {
    func value(_ key: String) throws -> D1Value {
        guard let value = self[key] else { throw D1Error("missing column \(key)") }
        return value
    }

    func optionalUUID(_ key: String) throws -> UUID? {
        switch try value(key) {
        case .null: return nil
        case .text(let text):
            guard let uuid = UUID(uuidString: text) else { throw D1Error("invalid uuid in \(key)") }
            return uuid
        default: throw D1Error("unexpected type in \(key)")
        }
    }

    func uuid(_ key: String) throws -> UUID {
        guard let value = try optionalUUID(key) else { throw D1Error("null in \(key)") }
        return value
    }

    func optionalData(_ key: String) throws -> Data? {
        switch try value(key) {
        case .null: return nil
        case .blob(let data): return data
        default: throw D1Error("unexpected type in \(key)")
        }
    }

    func data(_ key: String) throws -> Data {
        guard let value = try optionalData(key) else { throw D1Error("null in \(key)") }
        return value
    }

    func optionalInt(_ key: String) throws -> Int64? {
        switch try value(key) {
        case .null: return nil
        case .integer(let value): return value
        case .real(let value): return Int64(value)
        default: throw D1Error("unexpected type in \(key)")
        }
    }

    func int(_ key: String) throws -> Int64 {
        guard let value = try optionalInt(key) else { throw D1Error("null in \(key)") }
        return value
    }

    func bool(_ key: String) throws -> Bool { try int(key) != 0 }

    func optionalDate(_ key: String) throws -> Date? {
        try optionalInt(key).map { Date(timeIntervalSince1970: Double($0) / 1000) }
    }

    func date(_ key: String) throws -> Date {
        guard let value = try optionalDate(key) else { throw D1Error("null in \(key)") }
        return value
    }

    func optionalString(_ key: String) throws -> String? {
        switch try value(key) {
        case .null: return nil
        case .text(let text): return text
        default: throw D1Error("unexpected type in \(key)")
        }
    }

    func string(_ key: String) throws -> String {
        guard let value = try optionalString(key) else { throw D1Error("null in \(key)") }
        return value
    }
}
