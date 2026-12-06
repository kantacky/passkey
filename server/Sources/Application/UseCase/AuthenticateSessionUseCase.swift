public import Domain
import Foundation

/// セッショントークンから、ユーザーとセッションを引く。期限切れは未認証として扱う
public struct AuthenticateSessionUseCase: Sendable {
  /// 最終利用日時の書き込みを間引く間隔
  static let touchInterval: TimeInterval = 300

  let repository: any AuthRepository
  let configuration: AuthConfiguration
  let now: @Sendable () -> Date

  /// - Parameter allowRecovery: 回復セッションを受け付けるか
  public func execute(token: String, allowRecovery: Bool = false) async throws
    -> AuthenticatedContext
  {
    guard var session = try await repository.session(tokenHash: SessionIssuer.tokenHash(token))
    else {
      throw AuthError.unauthenticated
    }
    let current = now()
    guard session.isActive(at: current, idleLifetime: configuration.sessionIdleLifetime) else {
      throw AuthError.unauthenticated
    }
    if session.kind == .recovery && !allowRecovery {
      throw AuthError.recoverySessionRestricted
    }
    guard let user = try await repository.user(id: session.userID) else {
      throw AuthError.unauthenticated
    }
    if current.timeIntervalSince(session.lastSeenAt) >= Self.touchInterval {
      try await repository.touchSession(sessionID: session.id, at: current)
      session.lastSeenAt = current
    }
    return AuthenticatedContext(user: user, session: session)
  }
}
