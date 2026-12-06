import Foundation

public enum EmailAddress {
  /// 前後の空白を除き小文字にする
  public static func normalize(_ email: String) -> String {
    email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  }
}
