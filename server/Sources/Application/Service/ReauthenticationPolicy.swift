import Domain
import Foundation

/// 重要な操作の前に、メールでの本人確認が新しいかを確かめる
struct ReauthenticationPolicy: Sendable {
  let configuration: AuthConfiguration
  let now: @Sendable () -> Date

  func require(_ context: AuthenticatedContext) throws {
    guard context.session.kind == .normal else { throw AuthError.recoverySessionRestricted }
    guard
      context.session.isReauthenticated(
        at: now(), freshness: configuration.reauthenticationFreshness)
    else {
      throw AuthError.reauthenticationRequired
    }
  }
}
