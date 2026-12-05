public import Core
import Foundation
public import HTTPTypes
public import Hummingbird
import Logging
import NIOCore
import OpenAPIHummingbird
import OpenAPIRuntime
import Synchronization
import WebAuthn

extension HTTPField.Name {
  static let xClient = Self("X-Client")!
  static let xClientIP = Self("X-Client-IP")!
  static let xClientCountry = Self("X-Client-Country")!
  static let xFlowSecret = Self("X-Flow-Secret")!
}

struct RequestCredentials {
  var client: ClientKind
  var ip: String
  var country: String?
  var userAgent: String?
  var sessionToken: String?
  var sessionUsesCookie: Bool
  var flowSecret: String?
}

/// 生成コードのハンドラから、生のリクエストヘッダーと Set-Cookie の出力先に触るための文脈。
/// OpenAPI の Output で Set-Cookie を配列で返すと 1 行に連結されてしまうため、Cookie は
/// ``HTTPExchangeMiddleware`` が個別のヘッダーとして付ける。
final class HTTPExchange: Sendable {
  @TaskLocal static var current: HTTPExchange?

  let method: HTTPRequest.Method
  let headers: HTTPFields
  private let cookies = Mutex<[String]>([])

  init(method: HTTPRequest.Method, headers: HTTPFields) {
    self.method = method
    self.headers = headers
  }

  func setCookie(_ value: String) {
    cookies.withLock { $0.append(value) }
  }

  var responseCookies: [String] { cookies.withLock { $0 } }
}

extension AuthError: HTTPResponseError {
  public var status: HTTPResponse.Status { HTTPResponse.Status(code: statusCode) }

  public func response(from request: Request, context: some RequestContext) throws -> Response {
    var response = try context.responseEncoder.encode(
      Components.Schemas.ErrorResponse(error: .init(code: code, message: message)),
      from: request,
      context: context
    )
    response.status = status
    if let retryAfter {
      response.headers.append(.init(name: .retryAfter, value: String(retryAfter)))
    }
    return response
  }
}

public struct APIBuilder: Sendable {
  private let core: AuthCore

  public init(core: AuthCore) {
    self.core = core
  }

  public func router() throws -> Router<BasicRequestContext> {
    let router = Router(context: BasicRequestContext.self)
    router.add(middleware: APIErrorMiddleware())
    router.add(middleware: HTTPExchangeMiddleware())
    try APIHandler(core: core).registerHandlers(
      on: router, serverURL: try Servers.Server1.url())
    return router
  }
}

struct APIHandler: APIProtocol {
  let core: AuthCore

  // MARK: - Email verification

  func startEmailVerification(_ input: Operations.StartEmailVerification.Input) async throws
    -> Operations.StartEmailVerification.Output
  {
    guard case .json(let body) = input.body else { throw AuthError.invalidRequest() }
    let credentials = try credentials()
    let auth = try await optionalAuth(credentials)
    let result = try await core.startEmailVerification(
      email: body.email,
      purpose: VerificationPurpose(body.purpose),
      client: credentials.client,
      ip: credentials.ip,
      userAgent: credentials.userAgent,
      authenticatedContext: auth
    )
    if credentials.client == .web {
      setCookie(flowCookie(result.secret))
    }
    return .accepted(
      .init(
        body: .json(
          .init(
            id: result.id.uuidString,
            status: .init(result.status),
            secret: credentials.client == .ios ? result.secret : nil
          ))))
  }

  func getEmailVerification(_ input: Operations.GetEmailVerification.Input) async throws
    -> Operations.GetEmailVerification.Output
  {
    let id = try uuid(input.path.id)
    let credentials = try credentials()
    guard let secret = credentials.flowSecret else { throw AuthError.deviceMismatch }
    let status = try await core.emailVerificationStatus(id: id, secret: secret)
    return .ok(.init(body: .json(.init(id: id.uuidString, status: .init(status)))))
  }

  func verifyEmail(_ input: Operations.VerifyEmail.Input) async throws
    -> Operations.VerifyEmail.Output
  {
    let id = try uuid(input.path.id)
    guard case .json(let body) = input.body else { throw AuthError.invalidRequest() }
    let credentials = try credentials()
    guard let secret = credentials.flowSecret else { throw AuthError.deviceMismatch }
    let auth = try await optionalAuth(credentials)
    let result = try await core.verifyEmailVerification(
      id: id,
      secret: secret,
      token: body.token,
      code: body.code,
      authenticatedContext: auth,
      ip: credentials.ip,
      country: credentials.country,
      userAgent: credentials.userAgent
    )
    let response: Components.Schemas.VerifyEmailResponse
    switch result {
    case .signupVerified:
      response = .init(status: .verified)
    case .recoverySession(let issued):
      issueSession(issued, credentials: credentials, deleteFlowCookie: true)
      response = .init(
        status: .verified, kind: .recovery,
        token: credentials.client == .ios ? issued.token : nil)
    case .emailChanged(let issued, let email):
      issueSession(issued, credentials: credentials, deleteFlowCookie: true)
      response = .init(
        status: .verified, kind: .normal,
        token: credentials.client == .ios ? issued.token : nil, email: email)
    }
    return .ok(.init(body: .json(response)))
  }

  // MARK: - Registration

  func getRegistrationOptions(_ input: Operations.GetRegistrationOptions.Input) async throws
    -> Operations.GetRegistrationOptions.Output
  {
    let credentials = try credentials()
    let auth = try await optionalAuth(credentials, allowRecovery: true)
    let data = try await core.registrationOptions(
      flowSecret: auth == nil ? credentials.flowSecret : nil, authenticatedContext: auth)
    let options = data.options
    return .ok(
      .init(
        body: .json(
          .init(
            challenge: Data(options.challenge).pkBase64URLEncodedString(),
            rp: try transcode(options.relyingParty),
            user: try transcode(options.user),
            pubKeyCredParams: try transcode(options.publicKeyCredentialParameters),
            timeout: webAuthnMilliseconds(options.timeout),
            attestation: options.attestation.rawValue,
            authenticatorSelection: try options.authenticatorSelection.map(transcode),
            excludeCredentials: try transcode(data.excludeCredentials)
          ))))
  }

  func register(_ input: Operations.Register.Input) async throws -> Operations.Register.Output {
    guard case .json(let body) = input.body else { throw AuthError.invalidRequest() }
    let credentials = try credentials()
    let auth = try await optionalAuth(credentials, allowRecovery: true)
    let result = try await core.finishRegistration(
      input: try body.coreInput(),
      flowSecret: auth == nil ? credentials.flowSecret : nil,
      authenticatedContext: auth,
      userAgent: credentials.userAgent,
      country: credentials.country,
      client: credentials.client
    )
    let issuesSession = !result.session.token.isEmpty
    if issuesSession {
      issueSession(
        result.session,
        credentials: credentials,
        deleteFlowCookie: auth == nil && credentials.flowSecret != nil
      )
    }
    return .ok(
      .init(
        body: .json(
          .init(
            user: .init(result.user),
            passkey: .init(core.present(result.passkey)),
            token: credentials.client == .ios && issuesSession ? result.session.token : nil
          ))))
  }

  // MARK: - Authentication

  func getAuthenticationOptions(_ input: Operations.GetAuthenticationOptions.Input) async throws
    -> Operations.GetAuthenticationOptions.Output
  {
    let reauth: Bool
    switch input.body {
    case .json(let body): reauth = body.reauth ?? false
    case nil: reauth = false
    }
    let credentials = try credentials()
    let auth = try await optionalAuth(credentials, recoveryAsAnonymous: true)
    let data = try await core.authenticationOptions(reauth: reauth, authenticatedContext: auth)
    let options = data.options
    return .ok(
      .init(
        body: .json(
          .init(
            challenge: Data(options.challenge).pkBase64URLEncodedString(),
            rpId: options.relyingPartyID,
            allowCredentials: try options.allowCredentials.map(transcode),
            userVerification: options.userVerification?.rawValue,
            timeout: webAuthnMilliseconds(options.timeout)
          ))))
  }

  func authenticate(_ input: Operations.Authenticate.Input) async throws
    -> Operations.Authenticate.Output
  {
    guard case .json(let body) = input.body else { throw AuthError.invalidRequest() }
    let credentials = try credentials()
    let auth = try await optionalAuth(credentials, recoveryAsAnonymous: true)
    let result = try await core.finishAuthentication(
      input: try body.coreInput(),
      authenticatedContext: auth,
      ip: credentials.ip,
      userAgent: credentials.userAgent,
      client: credentials.client
    )
    issueSession(result.session, credentials: credentials)
    return .ok(
      .init(
        body: .json(
          .init(
            user: .init(result.user),
            token: credentials.client == .ios ? result.session.token : nil,
            reauthenticated: result.isReauthentication
          ))))
  }

  // MARK: - Sessions

  func listSessions(_ input: Operations.ListSessions.Input) async throws
    -> Operations.ListSessions.Output
  {
    let auth = try await requiredAuth()
    let sessions = try await core.listSessions(context: auth)
    return .ok(
      .init(body: .json(.init(sessions: sessions.map(Components.Schemas.SessionInfo.init)))))
  }

  func signOut(_ input: Operations.SignOut.Input) async throws -> Operations.SignOut.Output {
    let auth = try await requiredAuth(allowRecovery: true)
    try await core.signOut(context: auth)
    if try credentials().sessionUsesCookie {
      setCookie(deleteSessionCookie())
    }
    return .noContent(.init())
  }

  func revokeSession(_ input: Operations.RevokeSession.Input) async throws
    -> Operations.RevokeSession.Output
  {
    let id = try uuid(input.path.id)
    let auth = try await requiredAuth()
    try await core.revokeSession(id: id, context: auth)
    return .noContent(.init())
  }

  func revokeOtherSessions(_ input: Operations.RevokeOtherSessions.Input) async throws
    -> Operations.RevokeOtherSessions.Output
  {
    let auth = try await requiredAuth()
    try await core.revokeOtherSessions(context: auth)
    return .noContent(.init())
  }

  // MARK: - Me

  func getMe(_ input: Operations.GetMe.Input) async throws -> Operations.GetMe.Output {
    let auth = try await requiredAuth(allowRecovery: true)
    return .ok(
      .init(
        body: .json(
          .init(
            id: auth.user.id.uuidString,
            email: auth.user.email,
            userHandle: auth.user.userHandle.pkBase64URLEncodedString(),
            kind: .init(auth.session.kind),
            recoveredAt: auth.user.recoveredAt
          ))))
  }

  func deleteMe(_ input: Operations.DeleteMe.Input) async throws -> Operations.DeleteMe.Output {
    guard case .json(let body) = input.body else { throw AuthError.invalidRequest() }
    let auth = try await requiredAuth()
    let credentials = try credentials()
    try await core.deleteUser(email: body.email, context: auth, country: credentials.country)
    if credentials.sessionUsesCookie {
      setCookie(deleteSessionCookie())
    }
    return .noContent(.init())
  }

  // MARK: - Passkeys

  func listPasskeys(_ input: Operations.ListPasskeys.Input) async throws
    -> Operations.ListPasskeys.Output
  {
    let auth = try await requiredAuth()
    let passkeys = try await core.listPasskeys(context: auth)
    return .ok(.init(body: .json(.init(passkeys: passkeys.map(Components.Schemas.Passkey.init)))))
  }

  func renamePasskey(_ input: Operations.RenamePasskey.Input) async throws
    -> Operations.RenamePasskey.Output
  {
    let credentialID = try credentialID(input.path.id)
    guard case .json(let body) = input.body else { throw AuthError.invalidRequest() }
    let auth = try await requiredAuth()
    let passkey = try await core.renamePasskey(
      credentialID: credentialID, name: body.name, context: auth)
    return .ok(.init(body: .json(.init(passkey))))
  }

  func deletePasskey(_ input: Operations.DeletePasskey.Input) async throws
    -> Operations.DeletePasskey.Output
  {
    let credentialID = try credentialID(input.path.id)
    let auth = try await requiredAuth()
    let credentials = try credentials()
    let remaining = try await core.deletePasskey(
      credentialID: credentialID, context: auth, country: credentials.country)
    return .ok(
      .init(
        body: .json(
          .init(allAcceptedCredentialIds: remaining.map { $0.pkBase64URLEncodedString() }))))
  }

  // MARK: - Helpers

  private func exchange() throws -> HTTPExchange {
    guard let exchange = HTTPExchange.current else {
      preconditionFailure("HTTPExchangeMiddleware が登録されていない")
    }
    return exchange
  }

  private func credentials() throws -> RequestCredentials {
    let exchange = try exchange()
    let headers = exchange.headers
    let origin = headers[.origin]
    let client: ClientKind =
      origin != nil ? .web : (headers[.xClient] == "ios" ? .ios : .web)
    let cookieHeader = headers[values: .cookie].joined(separator: "; ")
    let cookieSession = cookieValue("session", from: cookieHeader)
    let flowCookie = cookieValue("flow", from: cookieHeader)
    let bearer = headers[.authorization].flatMap { value -> String? in
      guard value.hasPrefix("Bearer ") else { return nil }
      return String(value.dropFirst(7))
    }
    if cookieSession != nil && bearer != nil {
      throw AuthError.invalidRequest("Cookie と Bearer を同時に送ることはできません")
    }
    let mutating =
      exchange.method == .post || exchange.method == .patch || exchange.method == .delete
    if client == .web && mutating && (cookieSession != nil || flowCookie != nil) {
      guard origin == core.configuration.origin else { throw AuthError.originMismatch }
    }
    return RequestCredentials(
      client: client,
      ip: headers[.xClientIP] ?? "unknown",
      country: headers[.xClientCountry],
      userAgent: headers[.userAgent],
      sessionToken: cookieSession ?? bearer,
      sessionUsesCookie: cookieSession != nil,
      flowSecret: flowCookie ?? headers[.xFlowSecret]
    )
  }

  /// - Parameter recoveryAsAnonymous: 回復セッションを未認証として扱う。
  ///   回復セッションの Cookie が残っていてもパスキーでサインインできるようにするため。
  private func optionalAuth(
    _ credentials: RequestCredentials,
    allowRecovery: Bool = false,
    recoveryAsAnonymous: Bool = false
  ) async throws -> AuthenticatedContext? {
    guard let token = credentials.sessionToken else { return nil }
    do {
      return try await core.authenticate(token: token, allowRecovery: allowRecovery)
    } catch let error as AuthError where error == .unauthenticated {
      // 期限切れ・削除済みセッションの Cookie が残っていても、未認証として扱う
      return nil
    } catch let error as AuthError
      where recoveryAsAnonymous && error == .recoverySessionRestricted
    {
      return nil
    }
  }

  private func requiredAuth(allowRecovery: Bool = false) async throws -> AuthenticatedContext {
    guard let auth = try await optionalAuth(credentials(), allowRecovery: allowRecovery) else {
      throw AuthError.unauthenticated
    }
    return auth
  }

  private func issueSession(
    _ issued: IssuedSession, credentials: RequestCredentials, deleteFlowCookie: Bool = false
  ) {
    guard credentials.client == .web else { return }
    setCookie(sessionCookie(issued.token))
    if deleteFlowCookie {
      setCookie(deleteFlowCookieValue())
    }
  }

  private func setCookie(_ value: String) {
    HTTPExchange.current?.setCookie(value)
  }

  private func uuid(_ string: String) throws -> UUID {
    guard let id = UUID(uuidString: string) else { throw AuthError.invalidRequest() }
    return id
  }

  private func credentialID(_ string: String) throws -> Data {
    guard let id = Data(pkBase64URL: string) else { throw AuthError.invalidRequest() }
    return id
  }

  private func cookieValue(_ name: String, from header: String) -> String? {
    for part in header.split(separator: ";") {
      let pair = part.trimmingCharacters(in: .whitespaces).split(separator: "=", maxSplits: 1)
      guard pair.count == 2, pair[0] == "__Host-\(name)" else { continue }
      return String(pair[1])
    }
    return nil
  }

  private func sessionCookie(_ token: String) -> String {
    "__Host-session=\(token); HttpOnly; Secure; SameSite=Strict; Path=/"
  }

  private func deleteSessionCookie() -> String {
    "__Host-session=; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=0"
  }

  private func flowCookie(_ secret: String) -> String {
    "__Host-flow=\(secret); HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=1500"
  }

  private func deleteFlowCookieValue() -> String {
    "__Host-flow=; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=0"
  }
}

struct HTTPExchangeMiddleware<Context: RequestContext>: RouterMiddleware {
  @concurrent func handle(
    _ request: Request, context: Context,
    next: @concurrent (Request, Context) async throws -> Response
  ) async throws -> Response {
    let exchange = HTTPExchange(method: request.method, headers: request.headers)
    var response = try await HTTPExchange.$current.withValue(exchange) {
      try await next(request, context)
    }
    for cookie in exchange.responseCookies {
      response.headers.append(.init(name: .setCookie, value: cookie))
    }
    return response
  }
}

struct APIErrorMiddleware<Context: RequestContext>: RouterMiddleware {
  @concurrent func handle(
    _ request: Request, context: Context,
    next: @concurrent (Request, Context) async throws -> Response
  ) async throws -> Response {
    do {
      return try await next(request, context)
    } catch {
      if let authError = Self.authError(from: error) {
        return try authError.response(from: request, context: context)
      }
      context.logger.error(
        "unhandled_error",
        metadata: [
          "method": "\(request.method)",
          "path": "\(request.uri.path)",
          "error": "\(String(reflecting: error))",
        ]
      )
      var response = try context.responseEncoder.encode(
        Components.Schemas.ErrorResponse(
          error: .init(code: "internal_server_error", message: "サーバーエラーが発生しました")),
        from: request,
        context: context
      )
      response.status = .internalServerError
      return response
    }
  }

  /// 生成コードはハンドラのエラーとリクエストのデコード失敗を ``ServerError`` で包む。
  private static func authError(from error: any Error) -> AuthError? {
    if let authError = error as? AuthError { return authError }
    guard let serverError = error as? ServerError else { return nil }
    if let authError = serverError.underlyingError as? AuthError { return authError }
    // ハンドラに届く前（パスやボディのデコード）で失敗した
    if serverError.operationOutput == nil {
      return .invalidRequest()
    }
    return nil
  }
}
