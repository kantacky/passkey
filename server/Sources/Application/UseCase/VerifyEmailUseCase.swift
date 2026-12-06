public import Domain
public import Foundation
import Logging

/// 確認コードまたはマジックリンクのトークンでメールアドレスの所有を確かめ、目的ごとの処理を行う
public struct VerifyEmailUseCase: Sendable {
  /// この回数コードを間違えると、そのメールアドレスの進行中のフローをすべて無効にする
  static let maximumCodeFailuresPerHour = 5

  let repository: any AuthRepository
  let mailOutbox: any MailOutbox
  let configuration: AuthConfiguration
  let rateLimiter: RateLimiter
  let sessionIssuer: SessionIssuer
  let mailComposer: MailComposer
  let events: SecurityEventLogger
  let now: @Sendable () -> Date

  public func execute(
    id: UUID,
    secret: String,
    token: String?,
    code: String?,
    context: AuthenticatedContext? = nil,
    country: String? = nil,
    userAgent: String?
  ) async throws -> EmailVerificationVerifyResult {
    guard (token == nil) != (code == nil) else {
      throw AuthError.invalidRequest("token または code のどちらか一方を指定してください")
    }
    guard let flow = try await repository.emailVerification(id: id) else {
      throw AuthError.notFound
    }
    guard flow.secretHash == SecurityUtils.sha256(secret) else { throw AuthError.deviceMismatch }
    let current = now()
    guard flow.status(at: current) == .pending else { throw AuthError.flowExpired }

    if let token {
      guard SecurityUtils.sha256(token) == flow.tokenHash else { throw AuthError.invalidCode }
    } else if let code {
      guard code.range(of: #"^\d{6}$"#, options: .regularExpression) != nil else {
        throw AuthError.invalidCode
      }
      guard SecurityUtils.sha256(code) == flow.codeHash else {
        try await recordCodeFailure(flow: flow, at: current)
        throw AuthError.invalidCode
      }
    }

    switch flow.purpose {
    case .signup:
      try await repository.markEmailVerificationVerified(
        id: flow.id,
        verifiedAt: current,
        verifiedExpiresAt: current.addingTimeInterval(configuration.verifiedFlowLifetime)
      )
      events.record("email_verification_verified", ["purpose": "signup"])
      return .signupVerified
    case .recovery:
      return try await startRecovery(flow: flow, country: country, userAgent: userAgent, at: current)
    case .reauthentication:
      return try await reauthenticate(flow: flow, context: context, at: current)
    case .emailChange:
      return try await changeEmail(
        flow: flow, context: context, country: country, userAgent: userAgent, at: current)
    }
  }

  private func recordCodeFailure(flow: EmailVerification, at current: Date) async throws {
    let failures = try await rateLimiter.hit(
      "code_fail:email:\(SecurityUtils.sha256Hex(flow.email))", at: current)
    events.record(
      "email_code_failed", ["email_hash": "\(SecurityEventLogger.emailHash(flow.email))"])
    if failures >= Self.maximumCodeFailuresPerHour {
      try await repository.invalidateActiveEmailVerifications(email: flow.email, at: current)
    }
  }

  private func startRecovery(
    flow: EmailVerification, country: String?, userAgent: String?, at current: Date
  ) async throws -> EmailVerificationVerifyResult {
    guard let user = try await repository.user(email: flow.email) else {
      throw AuthError.invalidRequest()
    }
    let device = SecurityUtils.deviceLabel(userAgent: userAgent, client: flow.client)
    let issued = sessionIssuer.issue(
      userID: user.id, kind: .recovery, flowID: flow.id, deviceLabel: device)
    guard
      try await repository.consumeFlowAndCreateRecoverySession(
        flowID: flow.id, session: issued.session, consumedAt: current)
    else {
      throw AuthError.flowExpired
    }
    events.record("recovery_started", ["user_id": "\(user.id.uuidString)"])
    await mailOutbox.enqueue(
      mailComposer.notification(
        email: user.email, operation: "アカウント回復の開始", deviceLabel: device, country: country))
    return .recoverySession(issued)
  }

  private func reauthenticate(
    flow: EmailVerification, context: AuthenticatedContext?, at current: Date
  ) async throws -> EmailVerificationVerifyResult {
    guard let context, context.session.kind == .normal else { throw AuthError.unauthenticated }
    guard context.session.id == flow.sessionID, context.user.email == flow.email else {
      throw AuthError.deviceMismatch
    }
    let newToken = SecurityUtils.randomToken()
    guard
      let rotated = try await repository.consumeFlowAndReauthenticateSession(
        flowID: flow.id, sessionID: context.session.id,
        newTokenHash: SessionIssuer.tokenHash(newToken), at: current)
    else {
      throw AuthError.flowExpired
    }
    events.record("reauthentication_succeeded", ["user_id": "\(context.user.id.uuidString)"])
    return .reauthenticated(IssuedSession(session: rotated, token: newToken))
  }

  private func changeEmail(
    flow: EmailVerification, context: AuthenticatedContext?, country: String?,
    userAgent: String?, at current: Date
  ) async throws -> EmailVerificationVerifyResult {
    guard let context, context.session.kind == .normal else { throw AuthError.unauthenticated }
    guard context.session.id == flow.sessionID else { throw AuthError.deviceMismatch }
    guard context.session.userID == context.user.id else { throw AuthError.unauthenticated }
    let newToken = SecurityUtils.randomToken()
    let result = try await repository.changeEmailConsumingFlow(
      flowID: flow.id,
      userID: context.user.id,
      newEmail: flow.email,
      sessionID: context.session.id,
      newTokenHash: SessionIssuer.tokenHash(newToken),
      at: current
    )
    switch result {
    case .success: break
    case .emailTaken: throw AuthError.emailTaken
    case .flowUnavailable: throw AuthError.flowExpired
    case .sessionUnavailable: throw AuthError.unauthenticated
    }
    var rotated = context.session
    rotated.tokenHash = SessionIssuer.tokenHash(newToken)
    events.record("email_changed", ["user_id": "\(context.user.id.uuidString)"])
    let device = SecurityUtils.deviceLabel(userAgent: userAgent, client: flow.client)
    await mailOutbox.enqueue(
      mailComposer.notification(
        email: context.user.email, operation: "メールアドレス変更", deviceLabel: device,
        detail: "新しいアドレス: \(MailComposer.maskEmail(flow.email))", country: country))
    await mailOutbox.enqueue(
      mailComposer.notification(
        email: flow.email, operation: "メールアドレス変更の完了", deviceLabel: device, country: country))
    return .emailChanged(IssuedSession(session: rotated, token: newToken), email: flow.email)
  }
}
