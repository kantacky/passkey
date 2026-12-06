public import Foundation

public struct EmailVerification: Sendable, Equatable {
  public var id: UUID
  public var email: String
  public var purpose: VerificationPurpose
  public var sessionID: UUID?
  public var client: ClientKind
  public var tokenHash: Data
  public var codeHash: Data
  public var secretHash: Data
  public var createdAt: Date
  public var verifiedAt: Date?
  public var verifiedExpiresAt: Date?
  public var consumedAt: Date?
  public var invalidatedAt: Date?
  public var expiresAt: Date

  public init(
    id: UUID,
    email: String,
    purpose: VerificationPurpose,
    sessionID: UUID?,
    client: ClientKind,
    tokenHash: Data,
    codeHash: Data,
    secretHash: Data,
    createdAt: Date,
    verifiedAt: Date? = nil,
    verifiedExpiresAt: Date? = nil,
    consumedAt: Date? = nil,
    invalidatedAt: Date? = nil,
    expiresAt: Date
  ) {
    self.id = id
    self.email = email
    self.purpose = purpose
    self.sessionID = sessionID
    self.client = client
    self.tokenHash = tokenHash
    self.codeHash = codeHash
    self.secretHash = secretHash
    self.createdAt = createdAt
    self.verifiedAt = verifiedAt
    self.verifiedExpiresAt = verifiedExpiresAt
    self.consumedAt = consumedAt
    self.invalidatedAt = invalidatedAt
    self.expiresAt = expiresAt
  }

  public func status(at now: Date) -> FlowStatus {
    if consumedAt != nil { return .consumed }
    if invalidatedAt != nil { return .expired }
    if verifiedAt != nil {
      guard let verifiedExpiresAt, verifiedExpiresAt > now else { return .expired }
      return .verified
    }
    return expiresAt > now ? .pending : .expired
  }
}
