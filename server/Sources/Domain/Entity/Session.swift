public import Foundation

public struct Session: Sendable, Equatable {
  public var id: UUID
  public var userID: UUID
  public var tokenHash: Data
  public var kind: SessionKind
  public var flowID: UUID?
  public var fromRecovery: Bool
  public var deviceLabel: String
  public var reauthenticatedAt: Date?
  public var createdAt: Date
  public var lastSeenAt: Date
  public var expiresAt: Date

  public init(
    id: UUID,
    userID: UUID,
    tokenHash: Data,
    kind: SessionKind,
    flowID: UUID? = nil,
    fromRecovery: Bool = false,
    deviceLabel: String,
    reauthenticatedAt: Date?,
    createdAt: Date,
    lastSeenAt: Date,
    expiresAt: Date
  ) {
    self.id = id
    self.userID = userID
    self.tokenHash = tokenHash
    self.kind = kind
    self.flowID = flowID
    self.fromRecovery = fromRecovery
    self.deviceLabel = deviceLabel
    self.reauthenticatedAt = reauthenticatedAt
    self.createdAt = createdAt
    self.lastSeenAt = lastSeenAt
    self.expiresAt = expiresAt
  }

  /// 絶対期限とアイドル期限の両方の内側にあるか
  public func isActive(at now: Date, idleLifetime: TimeInterval) -> Bool {
    expiresAt > now && lastSeenAt.addingTimeInterval(idleLifetime) > now
  }

  /// 本人確認から `freshness` 秒以内か
  public func isReauthenticated(at now: Date, freshness: TimeInterval) -> Bool {
    guard let reauthenticatedAt else { return false }
    return reauthenticatedAt.addingTimeInterval(freshness) > now
  }
}
