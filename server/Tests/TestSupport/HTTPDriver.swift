public import Application
public import Foundation
public import HTTPTypes
public import Hummingbird
public import HummingbirdTesting
import NIOCore

/// HTTP の応答をテストで扱いやすい形にしたもの
public struct HTTPResult: Sendable {
  public var status: HTTPResponse.Status
  public var headers: HTTPFields
  public var body: Data

  public var json: [String: any Sendable] {
    (try? JSONSerialization.jsonObject(with: body)) as? [String: any Sendable] ?? [:]
  }

  public var errorCode: String? {
    (json["error"] as? [String: Any])?["code"] as? String
  }

  public var setCookies: [String] { headers[values: .setCookie] }

  public func string(_ key: String) -> String? { json[key] as? String }
}

/// ブラウザ（Cookie と Origin）または iOS アプリ（Bearer と X-Flow-Secret）として API を呼ぶ
public final class HTTPDriver: @unchecked Sendable {
  public enum Mode: Sendable { case web, ios }

  public let client: any TestClientProtocol
  public let mode: Mode
  public let origin: String
  public var cookies: [String: String] = [:]
  public var bearer: String?
  public var flowSecret: String?
  public var clientIP = "192.0.2.10"
  public var userAgent = AuthHarness.userAgent

  public init(client: any TestClientProtocol, mode: Mode, origin: String = AuthHarness.origin) {
    self.client = client
    self.mode = mode
    self.origin = origin
  }

  @discardableResult
  public func send(
    _ method: HTTPRequest.Method, _ path: String, json body: Any? = nil,
    headers extra: [(String, String)] = []
  ) async throws -> HTTPResult {
    var headers = HTTPFields()
    func add(_ name: String, _ value: String) {
      headers.append(HTTPField(name: HTTPField.Name(name)!, value: value))
    }
    add("X-Client-IP", clientIP)
    add("User-Agent", userAgent)
    switch mode {
    case .web:
      add("Origin", origin)
      if !cookies.isEmpty {
        add("Cookie", cookies.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: "; "))
      }
    case .ios:
      add("X-Client", "ios")
      if let bearer { add("Authorization", "Bearer \(bearer)") }
      if let flowSecret { add("X-Flow-Secret", flowSecret) }
    }
    var buffer: ByteBuffer?
    if let body {
      add("Content-Type", "application/json")
      buffer = ByteBuffer(bytes: try JSONSerialization.data(withJSONObject: body))
    }
    for (name, value) in extra { add(name, value) }

    let response = try await client.execute(
      uri: "/api/v1\(path)", method: method, headers: headers, body: buffer)
    let result = HTTPResult(
      status: response.status, headers: response.headers, body: Data(response.body.readableBytesView))
    for cookie in result.setCookies {
      let pair = cookie.split(separator: ";")[0].split(separator: "=", maxSplits: 1)
      let name = String(pair[0])
      let value = pair.count == 2 ? String(pair[1]) : ""
      if value.isEmpty || cookie.contains("Max-Age=0") {
        cookies.removeValue(forKey: name)
      } else {
        cookies[name] = value
      }
    }
    return result
  }

  /// iOS ではトークンとフローシークレットを応答から拾う
  public func remember(_ result: HTTPResult) {
    guard mode == .ios else { return }
    if let token = result.string("token") { bearer = token }
    if let secret = result.string("secret") { flowSecret = secret }
  }
}

// MARK: - WebAuthn の JSON



extension Data {
  public var base64URL: String { pkBase64URLEncodedStringForTests() }
}

public enum WebAuthnJSON {
  public static func registration(_ input: RegistrationCredentialInput) -> [String: Any] {
    [
      "id": input.id, "rawId": input.rawID.base64URL, "type": "public-key",
      "response": [
        "clientDataJSON": input.clientDataJSON.base64URL,
        "attestationObject": input.attestationObject.base64URL,
        "transports": input.transports,
      ],
    ]
  }

  public static func authentication(_ input: AuthenticationCredentialInput)
    -> [String: Any]
  {
    var response: [String: Any] = [
      "clientDataJSON": input.clientDataJSON.base64URL,
      "authenticatorData": input.authenticatorData.base64URL,
      "signature": input.signature.base64URL,
    ]
    response["userHandle"] = input.userHandle?.base64URL
    return [
      "id": input.id, "rawId": input.rawID.base64URL, "type": "public-key",
      "response": response, "authenticatorAttachment": input.authenticatorAttachment ?? "platform",
    ]
  }

  public static func data(base64URL string: String?) -> Data? {
    guard let string else { return nil }
    var base64 = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(
      of: "_", with: "/")
    while base64.count % 4 != 0 { base64.append("=") }
    return Data(base64Encoded: base64)
  }
}
