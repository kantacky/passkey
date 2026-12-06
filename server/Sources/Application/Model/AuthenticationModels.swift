public import Domain
public import Foundation
public import WebAuthn

public struct AuthenticationOptionsData: Sendable {
  public var options: PublicKeyCredentialRequestOptions
}

public struct AuthenticationCredentialInput: Sendable {
  public var id: String
  public var rawID: Data
  public var clientDataJSON: Data
  public var authenticatorData: Data
  public var signature: Data
  public var userHandle: Data?
  public var attestationObject: Data?
  public var authenticatorAttachment: String?

  public init(
    id: String,
    rawID: Data,
    clientDataJSON: Data,
    authenticatorData: Data,
    signature: Data,
    userHandle: Data?,
    attestationObject: Data? = nil,
    authenticatorAttachment: String? = nil
  ) {
    self.id = id
    self.rawID = rawID
    self.clientDataJSON = clientDataJSON
    self.authenticatorData = authenticatorData
    self.signature = signature
    self.userHandle = userHandle
    self.attestationObject = attestationObject
    self.authenticatorAttachment = authenticatorAttachment
  }
}

public struct AuthenticationResult: Sendable, Equatable {
  public var user: User
  public var session: IssuedSession
}
