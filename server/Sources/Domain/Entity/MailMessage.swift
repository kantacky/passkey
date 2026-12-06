public struct MailMessage: Sendable, Equatable {
  public var to: String
  public var subject: String
  public var text: String

  public init(to: String, subject: String, text: String) {
    self.to = to
    self.subject = subject
    self.text = text
  }
}
