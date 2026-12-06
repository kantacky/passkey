public import Foundation

public struct User: Sendable, Equatable {
  public var id: UUID
  public var userHandle: Data
  public var email: String
  public var createdAt: Date
  public var recoveredAt: Date?

  public init(id: UUID, userHandle: Data, email: String, createdAt: Date, recoveredAt: Date? = nil)
  {
    self.id = id
    self.userHandle = userHandle
    self.email = email
    self.createdAt = createdAt
    self.recoveredAt = recoveredAt
  }
}
