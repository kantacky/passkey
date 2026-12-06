public import Domain
import Foundation
import Logging

/// メールに確認コードとマジックリンクを送り、確認フローを始める。
/// アカウントの有無は応答から分からないようにし、案内はメールで伝える
public struct StartEmailVerificationUseCase: Sendable {
  static let maximumPerIPPerHour = 20
  static let maximumMailsPerEmailPerHour = 5
  static let resendInterval: TimeInterval = 60

  let repository: any AuthRepository
  let mailOutbox: any MailOutbox
  let configuration: AuthConfiguration
  let rateLimiter: RateLimiter
  let reauthentication: ReauthenticationPolicy
  let mailComposer: MailComposer
  let events: SecurityEventLogger
  let now: @Sendable () -> Date

  public func execute(
    email rawEmail: String?,
    purpose: VerificationPurpose,
    client: ClientKind,
    ip: String,
    context: AuthenticatedContext? = nil
  ) async throws -> EmailVerificationStartResult {
    var sessionID: UUID?
    let email: String
    switch purpose {
    case .reauthentication:
      // 本人確認はサインイン中のユーザーの現在のメールアドレスにだけ送る
      guard rawEmail == nil else {
        throw AuthError.invalidRequest("本人確認ではメールアドレスを指定できません")
      }
      guard let context else { throw AuthError.unauthenticated }
      guard context.session.kind == .normal else { throw AuthError.recoverySessionRestricted }
      sessionID = context.session.id
      email = context.user.email
    case .emailChange:
      guard let context else { throw AuthError.unauthenticated }
      try reauthentication.require(context)
      sessionID = context.session.id
      email = try Self.validatedEmail(rawEmail)
    case .signup, .recovery:
      email = try Self.validatedEmail(rawEmail)
    }

    let current = now()
    let ipCount = try await rateLimiter.hit(
      "email_verify:ip:\(SecurityUtils.normalizeClientIP(ip))", at: current)
    if ipCount > Self.maximumPerIPPerHour {
      events.record("rate_limited", ["scope": "email_verify_ip"])
      throw RateLimiter.rateLimited(at: current)
    }

    let emailCount = try await rateLimiter.hit(
      "email_verify:email:\(SecurityUtils.sha256Hex(email))", at: current)
    let latest = try await repository.latestEmailVerificationCreatedAt(
      email: email, purpose: purpose)
    let maySendMail =
      emailCount <= Self.maximumMailsPerEmailPerHour
      && (latest.map { $0.addingTimeInterval(Self.resendInterval) <= current } ?? true)

    try await repository.invalidateActiveEmailVerifications(
      email: email, purpose: purpose, at: current)

    let token = SecurityUtils.randomToken()
    let code = SecurityUtils.randomCode()
    let secret = SecurityUtils.randomToken()
    let flow = EmailVerification(
      id: SecurityUtils.uuidv7(at: current),
      email: email,
      purpose: purpose,
      sessionID: sessionID,
      client: client,
      tokenHash: SecurityUtils.sha256(token),
      codeHash: SecurityUtils.sha256(code),
      secretHash: SecurityUtils.sha256(secret),
      createdAt: current,
      expiresAt: current.addingTimeInterval(configuration.emailVerificationLifetime)
    )
    try await repository.createEmailVerification(flow)
    events.record(
      "email_verification_started",
      [
        "email_hash": "\(SecurityEventLogger.emailHash(email))",
        "purpose": "\(purpose.rawValue)",
      ])

    if maySendMail {
      let existingUser = try await repository.user(email: email)
      let message: MailMessage
      switch purpose {
      case .signup where existingUser != nil:
        message = mailComposer.accountAlreadyExists(email: email)
      case .recovery where existingUser == nil:
        message = mailComposer.accountNotFound(email: email)
      case .emailChange where existingUser != nil && existingUser?.id != context?.user.id:
        message = mailComposer.emailAlreadyUsed(email: email)
      default:
        message = mailComposer.verification(
          email: email, purpose: purpose, flowID: flow.id, token: token, code: code, client: client)
      }
      await mailOutbox.enqueue(message)
    }

    return EmailVerificationStartResult(id: flow.id, secret: secret, status: .pending)
  }

  static func validatedEmail(_ rawEmail: String?) throws -> String {
    let email = EmailAddress.normalize(rawEmail ?? "")
    guard email.contains("@"), email.count <= 320 else {
      throw AuthError.invalidRequest("メールアドレスが正しくありません")
    }
    return email
  }
}
