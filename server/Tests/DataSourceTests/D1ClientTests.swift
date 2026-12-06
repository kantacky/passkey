import Foundation
import Testing

@testable import DataSource

@Suite("D1Value の JSON 表現")
struct D1ValueCodingTests {
  @Test(
    "各型を往復できる",
    arguments: [
      D1Value.null, .integer(42), .integer(-1), .real(1.5), .text("こんにちは"),
      .blob(Data([0, 1, 2, 255])),
    ])
  func roundTrip(value: D1Value) throws {
    let data = try JSONEncoder().encode([value])
    #expect(try JSONDecoder().decode([D1Value].self, from: data) == [value])
  }

  @Test("BLOB は {\"blob\": base64} で送る")
  func blobShape() throws {
    let data = try JSONEncoder().encode(D1Value.blob(Data([1, 2, 3])))
    #expect(String(decoding: data, as: UTF8.self) == #"{"blob":"AQID"}"#)
  }

  @Test("D1 の応答の行を読める")
  func decodeRow() throws {
    let json = #"{"a":1,"b":"x","c":null,"d":2.5,"e":{"blob":"AQ=="}}"#
    let row = try JSONDecoder().decode(D1Row.self, from: Data(json.utf8))
    #expect(row["a"] == .integer(1))
    #expect(row["b"] == .text("x"))
    #expect(row["c"] == .null)
    #expect(row["d"] == .real(2.5))
    #expect(row["e"] == .blob(Data([1])))
  }

  @Test("未対応の値は拒否する")
  func unsupported() {
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(D1Value.self, from: Data(#"[1]"#.utf8))
    }
  }
}

@Suite("D1Error")
struct D1ErrorTests {
  @Test(
    "tx_guard の理由を取り出す",
    arguments: ["flow_unavailable", "session_unavailable", "email_taken", "credential_exists"])
  func guardReason(reason: String) {
    #expect(D1Error("D1_ERROR: CHECK constraint failed: \(reason)").guardReason == reason)
  }

  @Test("関係ないエラーは理由なし")
  func noGuardReason() {
    #expect(D1Error("CHECK constraint failed: other").guardReason == nil)
    #expect(D1Error("network").guardReason == nil)
  }

  @Test("一意制約違反を列名で判定する")
  func uniqueViolation() {
    let error = D1Error("UNIQUE constraint failed: users.email")
    #expect(error.isUniqueViolation())
    #expect(error.isUniqueViolation(on: "users.email"))
    #expect(!error.isUniqueViolation(on: "passkeys.id"))
    #expect(D1Error("PRIMARY KEY must be unique").isUniqueViolation())
    #expect(!D1Error("other").isUniqueViolation())
  }
}

@Suite("D1 の値の変換")
struct D1BindingTests {
  @Test("UUID は小文字、日時はミリ秒、真偽は 0/1 で保存する")
  func bind() {
    let uuid = UUID(uuidString: "FBFC3007-154E-4ECC-8C0B-6E020557D7BD")!
    #expect(D1Value.uuid(uuid) == .text("fbfc3007-154e-4ecc-8c0b-6e020557d7bd"))
    #expect(D1Value.uuid(nil) == .null)
    #expect(D1Value.date(Date(timeIntervalSince1970: 1.2345)) == .integer(1235))
    #expect(D1Value.date(nil) == .null)
    #expect(D1Value.bool(true) == .integer(1))
    #expect(D1Value.bool(false) == .integer(0))
    #expect(D1Value.data(Data([1])) == .blob(Data([1])))
    #expect(D1Value.string(nil) == .null)
  }

  @Test("行から型付きで読む")
  func read() throws {
    let uuid = UUID()
    let row: D1Row = [
      "id": .uuid(uuid), "at": .integer(1500), "flag": .integer(1), "blob": .blob(Data([7])),
      "name": .text("x"), "none": .null, "real": .real(3.9),
    ]
    #expect(try row.uuid("id") == uuid)
    #expect(try row.date("at") == Date(timeIntervalSince1970: 1.5))
    #expect(try row.bool("flag"))
    #expect(try row.data("blob") == Data([7]))
    #expect(try row.string("name") == "x")
    #expect(try row.int("real") == 3)
    #expect(try row.optionalUUID("none") == nil)
    #expect(try row.optionalDate("none") == nil)
    #expect(try row.optionalString("none") == nil)
    #expect(try row.optionalData("none") == nil)
  }

  @Test("列がない・NULL・型違い・壊れた UUID はエラー")
  func readErrors() {
    let row: D1Row = ["none": .null, "text": .text("not-a-uuid"), "int": .integer(1)]
    #expect(throws: D1Error.self) { try row.value("missing") }
    #expect(throws: D1Error.self) { try row.uuid("none") }
    #expect(throws: D1Error.self) { try row.uuid("text") }
    #expect(throws: D1Error.self) { try row.data("int") }
    #expect(throws: D1Error.self) { try row.string("int") }
    #expect(throws: D1Error.self) { try row.int("text") }
  }
}
