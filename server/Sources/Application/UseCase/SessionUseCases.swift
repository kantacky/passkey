public import Domain
public import Foundation
import Logging

/// 自分のセッションの一覧
public struct ListSessionsUseCase: Sendable {
  let repository: any AuthRepository

  public func execute(context: AuthenticatedContext) async throws -> [SessionInfo] {
    guard context.session.kind == .normal else { throw AuthError.recoverySessionRestricted }
    return try await repository.sessions(userID: context.user.id).map {
      SessionInfo(
        id: $0.id,
        deviceLabel: $0.deviceLabel,
        createdAt: $0.createdAt,
        lastSeenAt: $0.lastSeenAt,
        isCurrent: $0.id == context.session.id
      )
    }
  }
}

/// 今のセッションを終える（回復セッションも可）
public struct SignOutUseCase: Sendable {
  let repository: any AuthRepository
  let events: SecurityEventLogger

  public func execute(context: AuthenticatedContext) async throws {
    try await repository.deleteSession(id: context.session.id)
    events.record(
      "session_revoked", ["user_id": "\(context.user.id.uuidString)", "scope": "current"])
  }
}

/// 自分の別のセッションを 1 つ失効させる。他人のセッションは見つからない扱い
public struct RevokeSessionUseCase: Sendable {
  let repository: any AuthRepository
  let events: SecurityEventLogger

  public func execute(id: UUID, context: AuthenticatedContext) async throws {
    guard context.session.kind == .normal else { throw AuthError.recoverySessionRestricted }
    guard let target = try await repository.session(id: id), target.userID == context.user.id
    else {
      throw AuthError.notFound
    }
    try await repository.deleteSession(id: target.id)
    events.record(
      "session_revoked", ["user_id": "\(context.user.id.uuidString)", "scope": "selected"])
  }
}

/// 今のセッション以外をすべて失効させる
public struct RevokeOtherSessionsUseCase: Sendable {
  let repository: any AuthRepository
  let events: SecurityEventLogger

  public func execute(context: AuthenticatedContext) async throws {
    guard context.session.kind == .normal else { throw AuthError.recoverySessionRestricted }
    try await repository.deleteSessions(userID: context.user.id, except: context.session.id)
    events.record(
      "session_revoked", ["user_id": "\(context.user.id.uuidString)", "scope": "others"])
  }
}

/// アカウントとすべてのデータを消す。本人確認が必要
public struct DeleteAccountUseCase: Sendable {
  let repository: any AuthRepository
  let mailOutbox: any MailOutbox
  let reauthentication: ReauthenticationPolicy
  let mailComposer: MailComposer
  let events: SecurityEventLogger

  public func execute(context: AuthenticatedContext, country: String? = nil) async throws {
    try reauthentication.require(context)
    try await repository.deleteUser(userID: context.user.id)
    events.record("user_deleted", ["user_id": "\(context.user.id.uuidString)"])
    await mailOutbox.enqueue(
      mailComposer.notification(
        email: context.user.email, operation: "ユーザー削除",
        deviceLabel: context.session.deviceLabel, country: country))
  }
}

/// 期限切れのチャレンジ・フロー・セッション・古いレート制限カウンタを消す
public struct CleanupExpiredRecordsUseCase: Sendable {
  static let rateLimitRetention: TimeInterval = 48 * 3600

  let repository: any AuthRepository
  let configuration: AuthConfiguration
  let now: @Sendable () -> Date

  public func execute() async throws -> CleanupCounts {
    let current = now()
    return try await repository.cleanupExpired(
      now: current,
      idleBefore: current.addingTimeInterval(-configuration.sessionIdleLifetime),
      rateLimitWindowBefore: current.addingTimeInterval(-Self.rateLimitRetention)
    )
  }
}
