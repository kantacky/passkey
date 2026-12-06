public struct CleanupCounts: Sendable, Equatable {
  public var challenges: Int
  public var emailVerifications: Int
  public var sessions: Int
  public var rateLimitCounters: Int

  public init(challenges: Int, emailVerifications: Int, sessions: Int, rateLimitCounters: Int) {
    self.challenges = challenges
    self.emailVerifications = emailVerifications
    self.sessions = sessions
    self.rateLimitCounters = rateLimitCounters
  }
}
