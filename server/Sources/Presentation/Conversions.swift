import Application
import Domain
import Foundation
import WebAuthn

func webAuthnMilliseconds(_ duration: Duration?) -> Int? {
  guard let duration else { return nil }
  let components = duration.components
  return Int(
    clamping: components.seconds * 1000 + components.attoseconds / 1_000_000_000_000_000)
}

/// swift-webauthn の型は WebAuthn の JSON 表現で Encodable なので、同じ形の生成型へ JSON 経由で写す。
func transcode<Output: Decodable>(_ value: some Encodable) throws -> Output {
  try JSONDecoder().decode(Output.self, from: JSONEncoder().encode(value))
}

extension VerificationPurpose {
  init(_ purpose: Components.Schemas.VerificationPurpose) {
    switch purpose {
    case .signup: self = .signup
    case .recovery: self = .recovery
    case .emailChange: self = .emailChange
    case .reauthentication: self = .reauthentication
    }
  }
}

extension Components.Schemas.FlowStatus {
  init(_ status: FlowStatus) {
    switch status {
    case .pending: self = .pending
    case .verified: self = .verified
    case .consumed: self = .consumed
    case .expired: self = .expired
    }
  }
}

extension Components.Schemas.SessionKind {
  init(_ kind: SessionKind) {
    switch kind {
    case .normal: self = .normal
    case .recovery: self = .recovery
    }
  }
}

extension Components.Schemas.User {
  init(_ user: User) {
    self.init(
      id: user.id.uuidString,
      email: user.email,
      userHandle: user.userHandle.pkBase64URLEncodedString()
    )
  }
}

extension Components.Schemas.Passkey {
  init(_ passkey: PasskeyPresentation) {
    self.init(
      id: passkey.id,
      name: passkey.name,
      customName: passkey.customName,
      providerName: passkey.providerName,
      iconLight: passkey.iconLight,
      iconDark: passkey.iconDark,
      createdAt: passkey.createdAt,
      lastUsedAt: passkey.lastUsedAt,
      backupEligible: passkey.backupEligible,
      backupState: passkey.backupState,
      alg: passkey.alg,
      transports: passkey.transports,
      signCountAnomalyAt: passkey.signCountAnomalyAt
    )
  }
}

extension Components.Schemas.SessionInfo {
  init(_ session: SessionInfo) {
    self.init(
      id: session.id.uuidString,
      deviceLabel: session.deviceLabel,
      createdAt: session.createdAt,
      lastSeenAt: session.lastSeenAt,
      isCurrent: session.isCurrent
    )
  }
}

extension Components.Schemas.RegistrationCredential {
  func applicationInput() throws -> RegistrationCredentialInput {
    guard _type == "public-key",
      let rawID = Data(pkBase64URL: rawId),
      let clientData = Data(pkBase64URL: response.clientDataJSON),
      let attestation = Data(pkBase64URL: response.attestationObject)
    else {
      throw AuthError.invalidRequest()
    }
    return RegistrationCredentialInput(
      id: id,
      rawID: rawID,
      clientDataJSON: clientData,
      attestationObject: attestation,
      transports: response.transports ?? []
    )
  }
}

extension Components.Schemas.AuthenticationCredential {
  func applicationInput() throws -> AuthenticationCredentialInput {
    guard _type == "public-key",
      let rawID = Data(pkBase64URL: rawId),
      let clientData = Data(pkBase64URL: response.clientDataJSON),
      let authenticatorData = Data(pkBase64URL: response.authenticatorData),
      let signature = Data(pkBase64URL: response.signature)
    else {
      throw AuthError.invalidRequest()
    }
    return AuthenticationCredentialInput(
      id: id,
      rawID: rawID,
      clientDataJSON: clientData,
      authenticatorData: authenticatorData,
      signature: signature,
      userHandle: response.userHandle.flatMap { Data(pkBase64URL: $0) },
      attestationObject: response.attestationObject.flatMap { Data(pkBase64URL: $0) },
      authenticatorAttachment: authenticatorAttachment
    )
  }
}
