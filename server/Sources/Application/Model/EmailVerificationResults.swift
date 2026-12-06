public import Domain
public import Foundation

public struct EmailVerificationStartResult: Sendable, Equatable {
  public var id: UUID
  /// 操作を始めた端末だけが持つフローシークレット
  public var secret: String
  public var status: FlowStatus
}

public enum EmailVerificationVerifyResult: Sendable, Equatable {
  case signupVerified
  case recoverySession(IssuedSession)
  case emailChanged(IssuedSession, email: String)
  case reauthenticated(IssuedSession)
}
