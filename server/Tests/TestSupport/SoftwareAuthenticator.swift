public import Application
public import Crypto
public import Foundation
import Synchronization

/// ES256 の鍵をメモリに持つソフトウェア認証器。
/// 本物の WebAuthn 検証（署名・RP ID ハッシュ・フラグ）を通る応答を作る
public final class SoftwareAuthenticator: Sendable {
  public struct StoredCredential: Sendable {
    public var id: Data
    public var userHandle: Data
    public var privateKey: P256.Signing.PrivateKey
    public var signCount: UInt32
  }

  /// 応答の改変（異常系のテスト用）
  public struct Overrides: Sendable {
    public var clientDataType: String?
    public var origin: String?
    public var crossOrigin: Bool = false
    public var challenge: Data?
    public var rpID: String?
    public var userPresent = true
    public var userVerified = true
    public var backupEligible: Bool?
    public var backupState: Bool?
    public var attestationFormat = "none"
    public var algorithm: Int64 = -7
    public var signCount: UInt32?

    public init(
      clientDataType: String? = nil, origin: String? = nil, crossOrigin: Bool = false,
      challenge: Data? = nil, rpID: String? = nil, userPresent: Bool = true,
      userVerified: Bool = true, backupEligible: Bool? = nil, backupState: Bool? = nil,
      attestationFormat: String = "none", algorithm: Int64 = -7, signCount: UInt32? = nil
    ) {
      self.clientDataType = clientDataType
      self.origin = origin
      self.crossOrigin = crossOrigin
      self.challenge = challenge
      self.rpID = rpID
      self.userPresent = userPresent
      self.userVerified = userVerified
      self.backupEligible = backupEligible
      self.backupState = backupState
      self.attestationFormat = attestationFormat
      self.algorithm = algorithm
      self.signCount = signCount
    }
  }

  public static let iCloudKeychainAAGUID = UUID(uuidString: "FBFC3007-154E-4ECC-8C0B-6E020557D7BD")!

  public let rpID: String
  public let origin: String
  public let aaguid: UUID
  public let backupEligible: Bool
  private let credentials = Mutex<[Data: StoredCredential]>([:])

  public init(
    rpID: String, origin: String, aaguid: UUID = SoftwareAuthenticator.iCloudKeychainAAGUID,
    backupEligible: Bool = true
  ) {
    self.rpID = rpID
    self.origin = origin
    self.aaguid = aaguid
    self.backupEligible = backupEligible
  }

  public var storedCredentials: [StoredCredential] {
    credentials.withLock { Array($0.values) }
  }

  public func credential(for userHandle: Data) -> StoredCredential? {
    credentials.withLock { $0.values.first { $0.userHandle == userHandle } }
  }

  // MARK: - Registration

  /// 新しい鍵を作り、`navigator.credentials.create()` の応答を返す
  public func makeCredential(
    challenge: Data, userHandle: Data, credentialID: Data? = nil,
    transports: [String] = ["internal", "hybrid"], overrides: Overrides = Overrides()
  ) -> RegistrationCredentialInput {
    let id = credentialID ?? Data((0..<32).map { _ in UInt8.random(in: 0...255) })
    let key = P256.Signing.PrivateKey()
    let signCount = overrides.signCount ?? 0
    credentials.withLock {
      $0[id] = StoredCredential(
        id: id, userHandle: userHandle, privateKey: key, signCount: signCount)
    }

    let rawPublicKey = key.publicKey.rawRepresentation
    let coseKey = CBOR.map([
      (.int(1), .int(2)),
      (.int(3), .int(overrides.algorithm)),
      (.int(-1), .int(1)),
      (.int(-2), .bytes(rawPublicKey.prefix(32))),
      (.int(-3), .bytes(rawPublicKey.suffix(32))),
    ]).encoded

    var authData = authenticatorDataPrefix(
      overrides: overrides, attested: true, signCount: signCount)
    authData.append(contentsOf: Self.uuidBytes(aaguid))
    authData.append(contentsOf: [UInt8(id.count >> 8), UInt8(id.count & 0xff)])
    authData.append(id)
    authData.append(coseKey)

    let attestationObject = CBOR.map([
      (.text("fmt"), .text(overrides.attestationFormat)),
      (.text("attStmt"), .map([])),
      (.text("authData"), .bytes(authData)),
    ]).encoded

    return RegistrationCredentialInput(
      id: id.pkBase64URLEncodedStringForTests(),
      rawID: id,
      clientDataJSON: clientDataJSON(
        type: "webauthn.create", challenge: challenge, overrides: overrides),
      attestationObject: attestationObject,
      transports: transports
    )
  }

  // MARK: - Authentication

  /// 保存した鍵で `navigator.credentials.get()` の応答を返す
  public func getAssertion(
    challenge: Data, credentialID: Data? = nil, userHandle: Data? = nil,
    overrides: Overrides = Overrides()
  ) throws -> AuthenticationCredentialInput {
    let stored = try credentials.withLock { storage -> StoredCredential in
      let match =
        credentialID.flatMap { storage[$0] } ?? storage.values.first {
          userHandle == nil || $0.userHandle == userHandle
        }
      guard var match else { throw SoftwareAuthenticatorError.noCredential }
      match.signCount = overrides.signCount ?? (match.signCount + 1)
      storage[match.id] = match
      return match
    }
    let authData = authenticatorDataPrefix(
      overrides: overrides, attested: false, signCount: stored.signCount)
    let clientData = clientDataJSON(
      type: "webauthn.get", challenge: challenge, overrides: overrides)
    let signature = try stored.privateKey.signature(
      for: authData + Data(SHA256.hash(data: clientData))
    ).derRepresentation
    return AuthenticationCredentialInput(
      id: stored.id.pkBase64URLEncodedStringForTests(),
      rawID: stored.id,
      clientDataJSON: clientData,
      authenticatorData: authData,
      signature: signature,
      userHandle: userHandle ?? stored.userHandle,
      authenticatorAttachment: "platform"
    )
  }

  // MARK: - Helpers

  private func authenticatorDataPrefix(overrides: Overrides, attested: Bool, signCount: UInt32)
    -> Data
  {
    var data = Data(SHA256.hash(data: Data((overrides.rpID ?? rpID).utf8)))
    let backupEligible = overrides.backupEligible ?? self.backupEligible
    let backupState = overrides.backupState ?? backupEligible
    var flags: UInt8 = 0
    if overrides.userPresent { flags |= 0x01 }
    if overrides.userVerified { flags |= 0x04 }
    if backupEligible { flags |= 0x08 }
    if backupState { flags |= 0x10 }
    if attested { flags |= 0x40 }
    data.append(flags)
    data.append(contentsOf: (0..<4).reversed().map { UInt8((signCount >> ($0 * 8)) & 0xff) })
    return data
  }

  private func clientDataJSON(type: String, challenge: Data, overrides: Overrides) -> Data {
    let json = """
      {"type":"\(overrides.clientDataType ?? type)","challenge":"\((overrides.challenge ?? challenge).pkBase64URLEncodedStringForTests())","origin":"\(overrides.origin ?? origin)","crossOrigin":\(overrides.crossOrigin)}
      """
    return Data(json.utf8)
  }

  private static func uuidBytes(_ uuid: UUID) -> [UInt8] {
    withUnsafeBytes(of: uuid.uuid) { Array($0) }
  }
}

public enum SoftwareAuthenticatorError: Error {
  case noCredential
}

extension Data {
  func pkBase64URLEncodedStringForTests() -> String {
    base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }
}
