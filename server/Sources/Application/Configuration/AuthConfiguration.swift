public import Foundation

public struct AuthConfiguration: Sendable {
  public var rpID: String
  public var rpName: String
  public var origin: String
  public var challengeLifetime: TimeInterval
  public var emailVerificationLifetime: TimeInterval
  public var verifiedFlowLifetime: TimeInterval
  public var sessionIdleLifetime: TimeInterval
  public var sessionAbsoluteLifetime: TimeInterval
  public var recoverySessionLifetime: TimeInterval
  public var reauthenticationFreshness: TimeInterval
  public var maximumSessionsPerUser: Int

  public init(
    rpID: String,
    rpName: String = "Passkey",
    origin: String,
    challengeLifetime: TimeInterval = 300,
    emailVerificationLifetime: TimeInterval = 600,
    verifiedFlowLifetime: TimeInterval = 900,
    sessionIdleLifetime: TimeInterval = 3600,
    sessionAbsoluteLifetime: TimeInterval = 24 * 3600,
    recoverySessionLifetime: TimeInterval = 900,
    reauthenticationFreshness: TimeInterval = 300,
    maximumSessionsPerUser: Int = 20
  ) {
    self.rpID = rpID
    self.rpName = rpName
    self.origin = origin
    self.challengeLifetime = challengeLifetime
    self.emailVerificationLifetime = emailVerificationLifetime
    self.verifiedFlowLifetime = verifiedFlowLifetime
    self.sessionIdleLifetime = sessionIdleLifetime
    self.sessionAbsoluteLifetime = sessionAbsoluteLifetime
    self.recoverySessionLifetime = recoverySessionLifetime
    self.reauthenticationFreshness = reauthenticationFreshness
    self.maximumSessionsPerUser = maximumSessionsPerUser
  }
}
