import Domain
import Foundation

/// パスキーを、提供元の名前・アイコンと既定の表示名を付けた形にする
struct PasskeyPresenter: Sendable {
  let catalog: AAGUIDCatalog

  func present(_ passkey: Passkey) -> PasskeyPresentation {
    let providerName = catalog.providerName(aaguid: passkey.aaguid)
    let icons = catalog.icons(aaguid: passkey.aaguid)
    let defaultName =
      "\(providerName ?? "パスキー")（\(Self.displayDateFormatter.string(from: passkey.createdAt))）"
    return PasskeyPresentation(
      id: passkey.id.pkBase64URLEncodedString(),
      name: passkey.name ?? defaultName,
      customName: passkey.name,
      providerName: providerName,
      iconLight: icons.light,
      iconDark: icons.dark,
      createdAt: passkey.createdAt,
      lastUsedAt: passkey.lastUsedAt,
      backupEligible: passkey.backupEligible,
      backupState: passkey.backupState,
      alg: passkey.alg,
      transports: passkey.transports,
      signCountAnomalyAt: passkey.signCountAnomalyAt
    )
  }

  private static let displayDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "ja_JP")
    formatter.dateFormat = "yyyy/MM/dd"
    return formatter
  }()
}
