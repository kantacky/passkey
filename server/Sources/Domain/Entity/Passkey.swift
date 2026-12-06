public import Foundation

public struct Passkey: Sendable, Equatable {
  public var id: Data
  public var userID: UUID
  public var publicKey: Data
  public var alg: Int
  public var signCount: Int64
  public var signCountAnomalyAt: Date?
  public var aaguid: UUID?
  public var transports: [String]
  public var uvInitialized: Bool
  public var backupEligible: Bool
  public var backupState: Bool
  public var name: String?
  public var createdAt: Date
  public var lastUsedAt: Date?

  public init(
    id: Data,
    userID: UUID,
    publicKey: Data,
    alg: Int,
    signCount: Int64,
    signCountAnomalyAt: Date? = nil,
    aaguid: UUID?,
    transports: [String],
    uvInitialized: Bool,
    backupEligible: Bool,
    backupState: Bool,
    name: String? = nil,
    createdAt: Date,
    lastUsedAt: Date? = nil
  ) {
    self.id = id
    self.userID = userID
    self.publicKey = publicKey
    self.alg = alg
    self.signCount = signCount
    self.signCountAnomalyAt = signCountAnomalyAt
    self.aaguid = aaguid
    self.transports = transports
    self.uvInitialized = uvInitialized
    self.backupEligible = backupEligible
    self.backupState = backupState
    self.name = name
    self.createdAt = createdAt
    self.lastUsedAt = lastUsedAt
  }

  /// 認証器が返した署名カウンタが巻き戻っていないか。
  /// 両方 0 のときはカウンタを実装しない認証器なので異常としない。
  public func isSignCountAnomaly(newSignCount: Int64) -> Bool {
    (newSignCount != 0 || signCount != 0) && newSignCount <= signCount
  }
}
