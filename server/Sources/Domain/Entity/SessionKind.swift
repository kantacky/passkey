/// セッションの種類。回復セッションはパスキーの登録にしか使えない
public enum SessionKind: String, Codable, Sendable, Equatable {
  case normal
  case recovery
}
