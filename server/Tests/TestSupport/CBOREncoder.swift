public import Foundation

/// テストで認証器の応答を組み立てるための最小限の CBOR エンコーダ
public indirect enum CBOR: Sendable {
  case unsigned(UInt64)
  case negative(Int64)
  case bytes(Data)
  case text(String)
  case array([CBOR])
  /// 順序を保つためにペアの配列で持つ
  case map([(CBOR, CBOR)])

  public var encoded: Data {
    switch self {
    case .unsigned(let value): return Self.header(major: 0, value)
    case .negative(let value): return Self.header(major: 1, UInt64(-1 - value))
    case .bytes(let data): return Self.header(major: 2, UInt64(data.count)) + data
    case .text(let string):
      let data = Data(string.utf8)
      return Self.header(major: 3, UInt64(data.count)) + data
    case .array(let items):
      return items.reduce(Self.header(major: 4, UInt64(items.count))) { $0 + $1.encoded }
    case .map(let pairs):
      return pairs.reduce(Self.header(major: 5, UInt64(pairs.count))) {
        $0 + $1.0.encoded + $1.1.encoded
      }
    }
  }

  public static func int(_ value: Int64) -> CBOR {
    value >= 0 ? .unsigned(UInt64(value)) : .negative(value)
  }

  private static func header(major: UInt8, _ value: UInt64) -> Data {
    let prefix = major << 5
    switch value {
    case 0..<24: return Data([prefix | UInt8(value)])
    case 24...0xff: return Data([prefix | 24, UInt8(value)])
    case 0x100...0xffff: return Data([prefix | 25, UInt8(value >> 8), UInt8(value & 0xff)])
    case 0x10000...0xffff_ffff:
      return Data([prefix | 26] + (0..<4).reversed().map { UInt8((value >> ($0 * 8)) & 0xff) })
    default:
      return Data([prefix | 27] + (0..<8).reversed().map { UInt8((value >> ($0 * 8)) & 0xff) })
    }
  }
}
