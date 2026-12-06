public import Foundation

public struct WebAuthnChallenge: Sendable, Equatable {
  public var id: UUID
  public var challenge: Data
  public var purpose: ChallengePurpose
  public var userID: UUID?
  public var sessionID: UUID?
  public var flowID: UUID?
  public var userHandle: Data?
  public var expiresAt: Date

  public init(
    id: UUID,
    challenge: Data,
    purpose: ChallengePurpose,
    userID: UUID? = nil,
    sessionID: UUID? = nil,
    flowID: UUID? = nil,
    userHandle: Data? = nil,
    expiresAt: Date
  ) {
    self.id = id
    self.challenge = challenge
    self.purpose = purpose
    self.userID = userID
    self.sessionID = sessionID
    self.flowID = flowID
    self.userHandle = userHandle
    self.expiresAt = expiresAt
  }
}
