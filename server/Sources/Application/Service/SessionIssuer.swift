import Domain
import Foundation

/// 新しいセッションとトークンを作る（保存はしない）
struct SessionIssuer: Sendable {
  let configuration: AuthConfiguration
  let now: @Sendable () -> Date

  static func tokenHash(_ token: String) -> Data {
    SecurityUtils.sha256(token)
  }

  func issue(
    userID: UUID, kind: SessionKind, flowID: UUID? = nil, fromRecovery: Bool = false,
    deviceLabel: String
  ) -> IssuedSession {
    let current = now()
    let token = SecurityUtils.randomToken()
    let lifetime =
      kind == .recovery
      ? configuration.recoverySessionLifetime : configuration.sessionAbsoluteLifetime
    let session = Session(
      id: SecurityUtils.uuidv7(at: current),
      userID: userID,
      tokenHash: Self.tokenHash(token),
      kind: kind,
      flowID: flowID,
      fromRecovery: fromRecovery,
      deviceLabel: deviceLabel,
      reauthenticatedAt: nil,
      createdAt: current,
      lastSeenAt: current,
      expiresAt: current.addingTimeInterval(lifetime)
    )
    return IssuedSession(session: session, token: token)
  }
}
