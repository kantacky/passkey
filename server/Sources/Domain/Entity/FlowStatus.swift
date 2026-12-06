/// メールでの確認フローの状態
public enum FlowStatus: String, Codable, Sendable, Equatable {
  case pending
  case verified
  case consumed
  case expired
}
