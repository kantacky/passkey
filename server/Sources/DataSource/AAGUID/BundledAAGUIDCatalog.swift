public import Domain
import Foundation

extension AAGUIDCatalog {
  /// passkey-authenticator-aaguids の JSON を同梱リソースから読む。読めなければ空のカタログ
  public static func bundled() -> AAGUIDCatalog {
    guard let url = Bundle.module.url(forResource: "aaguid", withExtension: "json"),
      let data = try? Data(contentsOf: url),
      let entries = try? JSONDecoder().decode([String: AAGUIDCatalogEntry].self, from: data)
    else {
      return AAGUIDCatalog(entries: [:])
    }
    return AAGUIDCatalog(entries: entries)
  }
}
