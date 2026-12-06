/// 認証済みのリクエストのユーザーとセッション
public struct AuthenticatedContext: Sendable, Equatable {
  public var user: User
  public var session: Session

  public init(user: User, session: Session) {
    self.user = user
    self.session = session
  }
}
