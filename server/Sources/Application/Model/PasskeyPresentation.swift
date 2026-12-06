public import Foundation

/// 画面に出すパスキーの情報
public struct PasskeyPresentation: Codable, Sendable, Equatable {
  public var id: String
  public var name: String
  public var customName: String?
  public var providerName: String?
  public var iconLight: String?
  public var iconDark: String?
  public var createdAt: Date
  public var lastUsedAt: Date?
  public var backupEligible: Bool
  public var backupState: Bool
  public var alg: Int
  public var transports: [String]
  public var signCountAnomalyAt: Date?
}
