public import Domain
public import Foundation
public import WebAuthn

public struct RegistrationOptionsData: Sendable {
  public var options: PublicKeyCredentialCreationOptions
  public var excludeCredentials: [PublicKeyCredentialDescriptor]
}

public struct RegistrationCredentialInput: Sendable {
  public var id: String
  public var rawID: Data
  public var clientDataJSON: Data
  public var attestationObject: Data
  public var transports: [String]

  public init(
    id: String, rawID: Data, clientDataJSON: Data, attestationObject: Data,
    transports: [String] = []
  ) {
    self.id = id
    self.rawID = rawID
    self.clientDataJSON = clientDataJSON
    self.attestationObject = attestationObject
    self.transports = transports
  }
}

public struct RegistrationResult: Sendable, Equatable {
  public var user: User
  public var passkey: Passkey
  public var presentation: PasskeyPresentation
  /// 新しく発行したセッション。サインイン中のパスキー追加では nil
  public var issuedSession: IssuedSession?
}
