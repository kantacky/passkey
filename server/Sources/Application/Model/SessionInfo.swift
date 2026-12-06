public import Foundation

/// 画面に出すセッションの情報
public struct SessionInfo: Codable, Sendable, Equatable {
  public var id: UUID
  public var deviceLabel: String
  public var createdAt: Date
  public var lastSeenAt: Date
  public var isCurrent: Bool
}
