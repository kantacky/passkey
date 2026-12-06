public import WebAuthn

public enum WebAuthnPolicy {
  /// 受け付ける公開鍵アルゴリズム（優先順）
  public static var supportedCredentialParameters: [PublicKeyCredentialParameters] {
    [
      PublicKeyCredentialParameters(alg: .algEdDSA),
      PublicKeyCredentialParameters(alg: .algES256),
      PublicKeyCredentialParameters(alg: .algRS256),
    ]
  }

  static let ceremonyTimeout: Duration = .milliseconds(240_000)
}
