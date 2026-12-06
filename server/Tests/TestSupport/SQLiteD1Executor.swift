#if canImport(SQLite3)
public import Foundation
import SQLite3

public import DataSource


/// Emulates D1 `batch()` on a local SQLite database: statements run sequentially in one transaction,
/// and the database is single-writer, as D1 is.
public actor SQLiteD1Executor: D1Executor {
  private nonisolated(unsafe) let handle: OpaquePointer?

  public init() throws {
    var db: OpaquePointer?
    guard sqlite3_open(":memory:", &db) == SQLITE_OK else { throw D1Error("open failed") }
    handle = db
    try Self.exec(db, "PRAGMA foreign_keys = ON")
    let migrations = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("migrations")
    for file in try FileManager.default.contentsOfDirectory(atPath: migrations.path).sorted()
    where file.hasSuffix(".sql") {
      try Self.exec(
        db, String(contentsOf: migrations.appendingPathComponent(file), encoding: .utf8))
    }
  }

  deinit { sqlite3_close(handle) }

  private func exec(_ sql: String) throws { try Self.exec(handle, sql) }

  private static func exec(_ handle: OpaquePointer?, _ sql: String) throws {
    guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else {
      throw D1Error(String(cString: sqlite3_errmsg(handle)))
    }
  }

  public func batch(_ statements: [D1Statement]) async throws -> [D1Result] {
    try exec("BEGIN IMMEDIATE")
    do {
      let results = try statements.map(run)
      try exec("COMMIT")
      return results
    } catch {
      try? exec("ROLLBACK")
      throw error
    }
  }

  private func run(_ statement: D1Statement) throws -> D1Result {
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(handle, statement.sql, -1, &stmt, nil) == SQLITE_OK else {
      throw D1Error(String(cString: sqlite3_errmsg(handle)))
    }
    defer { sqlite3_finalize(stmt) }
    let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    for (index, value) in statement.params.enumerated() {
      let position = Int32(index + 1)
      switch value {
      case .null: sqlite3_bind_null(stmt, position)
      case .integer(let value): sqlite3_bind_int64(stmt, position, value)
      case .real(let value): sqlite3_bind_double(stmt, position, value)
      case .text(let value): sqlite3_bind_text(stmt, position, value, -1, transient)
      case .blob(let value):
        _ = value.withUnsafeBytes {
          sqlite3_bind_blob(stmt, position, $0.baseAddress, Int32(value.count), transient)
        }
      }
    }
    var rows: [D1Row] = []
    while true {
      let step = sqlite3_step(stmt)
      if step == SQLITE_DONE { break }
      guard step == SQLITE_ROW else { throw D1Error(String(cString: sqlite3_errmsg(handle))) }
      var row: D1Row = [:]
      for column in 0..<sqlite3_column_count(stmt) {
        let name = String(cString: sqlite3_column_name(stmt, column))
        switch sqlite3_column_type(stmt, column) {
        case SQLITE_INTEGER: row[name] = .integer(sqlite3_column_int64(stmt, column))
        case SQLITE_FLOAT: row[name] = .real(sqlite3_column_double(stmt, column))
        case SQLITE_TEXT: row[name] = .text(String(cString: sqlite3_column_text(stmt, column)))
        case SQLITE_BLOB:
          let count = Int(sqlite3_column_bytes(stmt, column))
          row[name] = .blob(
            count == 0 ? Data() : Data(bytes: sqlite3_column_blob(stmt, column), count: count))
        default: row[name] = .null
        }
      }
      rows.append(row)
    }
    let isQuery = statement.sql.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
      .hasPrefix("SELECT")
    return D1Result(rows: rows, changes: isQuery ? 0 : Int(sqlite3_changes(handle)))
  }
}
#endif
