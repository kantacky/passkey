import Domain
import Foundation

/// 送るメールの文面を組み立てる
struct MailComposer: Sendable {
  let configuration: AuthConfiguration
  let now: @Sendable () -> Date

  func magicLink(flowID: UUID, token: String, client: ClientKind) -> String {
    let path = client == .ios ? "/app/verify" : "/verify"
    return "https://\(configuration.rpID)\(path)?flow=\(flowID.uuidString)#token=\(token)"
  }

  func verification(
    email: String, purpose: VerificationPurpose, flowID: UUID, token: String, code: String,
    client: ClientKind
  ) -> MailMessage {
    let action: String
    switch purpose {
    case .signup: action = "アカウント作成"
    case .recovery: action = "アカウント回復"
    case .emailChange: action = "メールアドレス変更"
    case .reauthentication: action = "本人確認"
    }
    let link = magicLink(flowID: flowID, token: token, client: client)
    return MailMessage(
      to: email,
      subject: "【\(code)】Passkey の\(action)確認コード",
      text: """
        確認コード: \(code)

        \(action)を続けるには、操作を始めた画面でこの 6 桁のコードを入力してください。
        同じ端末では次のリンクからも確認できます（10 分間有効、1 回限り）:
        \(link)

        このメールに心当たりがない場合は破棄してください。
        """
    )
  }

  func accountAlreadyExists(email: String) -> MailMessage {
    MailMessage(
      to: email,
      subject: "Passkey アカウントは既にあります",
      text: "このメールアドレスのアカウントは既にあります。サインインまたはアカウント回復をしてください。"
    )
  }

  func accountNotFound(email: String) -> MailMessage {
    MailMessage(
      to: email,
      subject: "Passkey アカウントが見つかりません",
      text: "このメールアドレスのアカウントはありません。新規登録からアカウントを作成してください。"
    )
  }

  func emailAlreadyUsed(email: String) -> MailMessage {
    MailMessage(
      to: email,
      subject: "このメールアドレスは既に使われています",
      text: "このメールアドレスは既に使われているため、Passkey アカウントのメールアドレスには変更できません。"
    )
  }

  func notification(
    email: String, operation: String, deviceLabel: String, detail: String = "",
    country: String? = nil
  ) -> MailMessage {
    MailMessage(
      to: email,
      subject: "Passkey アカウントの\(operation)",
      text: """
        Passkey アカウントで次の操作が行われました。

        操作: \(operation)
        日時: \(ISO8601DateFormatter().string(from: now()))
        端末: \(deviceLabel)
        おおよその地域（国）: \(Self.countryDisplayName(country))
        \(detail)

        心当たりがない場合は、速やかにアカウント回復を行い、不明なパスキーとセッションを失効させてください。
        """
    )
  }

  /// ISO 3166-1 alpha-2 の国コードを日本語の国名にする。不正・不明なら「不明」
  static func countryDisplayName(_ country: String?) -> String {
    guard let country,
      country.range(of: #"^[A-Za-z0-9-]{2,8}$"#, options: .regularExpression) != nil
    else {
      return "不明"
    }
    let normalized = country.uppercased()
    return Locale(identifier: "ja_JP").localizedString(forRegionCode: normalized) ?? normalized
  }

  /// `user@example.com` → `u***@example.com`
  static func maskEmail(_ email: String) -> String {
    guard let at = email.firstIndex(of: "@") else { return "***" }
    return "\(email[..<at].prefix(1))***\(email[at...])"
  }
}
