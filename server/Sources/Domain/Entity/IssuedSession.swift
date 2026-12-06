/// 発行したセッションと、クライアントに一度だけ渡す平文のトークン
public struct IssuedSession: Sendable, Equatable {
  public var session: Session
  public var token: String

  public init(session: Session, token: String) {
    self.session = session
    self.token = token
  }
}
