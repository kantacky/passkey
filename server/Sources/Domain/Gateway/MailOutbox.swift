/// メールを送信待ちに入れる。送信の成否は呼び出し側に返さない（応答を送信結果によらず同じにするため）
public protocol MailOutbox: Sendable {
  func enqueue(_ message: MailMessage) async
}
