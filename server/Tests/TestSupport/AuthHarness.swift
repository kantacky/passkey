public import Application
public import Domain
public import Foundation
public import Infrastructure
import Logging
import WebAuthn

/// 本物のユースケースを、プロセス外の依存だけ差し替えて組み立てるテスト用ハーネス
public struct AuthHarness: Sendable {
  public static let rpID = "passkey.example.com"
  public static let origin = "https://passkey.example.com"
  public static let ip = "192.0.2.10"
  public static let userAgent =
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

  public static func defaultConfiguration() -> AuthConfiguration {
    AuthConfiguration(rpID: rpID, origin: origin)
  }

  public let repository: any AuthRepository
  public let outbox: RecordingMailOutbox
  public let clock: TestClock
  public let authenticator: SoftwareAuthenticator
  public let app: AuthApplication

  public init(
    repository: any AuthRepository = InMemoryAuthRepository(),
    configuration: AuthConfiguration = AuthHarness.defaultConfiguration(),
    aaguidCatalog: AAGUIDCatalog = AAGUIDCatalog(entries: [:]),
    clock: TestClock = TestClock()
  ) {
    self.repository = repository
    self.outbox = RecordingMailOutbox()
    self.clock = clock
    self.authenticator = SoftwareAuthenticator(
      rpID: configuration.rpID, origin: configuration.origin)
    self.app = AuthApplication(
      repository: repository, mailOutbox: outbox, configuration: configuration,
      aaguidCatalog: aaguidCatalog, logger: Logger(label: "test"), now: clock.provider)
  }

  // MARK: - メールでの本人確認

  public func startVerification(
    email: String?, purpose: VerificationPurpose, client: ClientKind = .web,
    context: AuthenticatedContext? = nil
  ) async throws -> EmailVerificationStartResult {
    try await app.startEmailVerification.execute(
      email: email, purpose: purpose, client: client, ip: Self.ip, context: context)
  }

  /// 本人確認を始め、届いたコードで完了する
  @discardableResult
  public func verify(
    email: String?, purpose: VerificationPurpose, context: AuthenticatedContext? = nil,
    client: ClientKind = .web
  ) async throws -> (started: EmailVerificationStartResult, result: EmailVerificationVerifyResult) {
    let started = try await startVerification(
      email: email, purpose: purpose, client: client, context: context)
    let code = try require_(outbox.latestCode(to: EmailAddress.normalize(email ?? context?.user.email ?? "")))
    let result = try await app.verifyEmail.execute(
      id: started.id, secret: started.secret, token: nil, code: code, context: context,
      userAgent: Self.userAgent)
    return (started, result)
  }

  // MARK: - アカウント

  public struct Account: Sendable {
    public var user: User
    public var token: String
    public var context: AuthenticatedContext
    public var credentialID: Data
  }

  /// メール確認からパスキー登録までを済ませ、サインイン済みのアカウントを返す
  public func signUp(email: String = "user@example.com", client: ClientKind = .web)
    async throws -> Account
  {
    let (started, _) = try await verify(email: email, purpose: .signup, client: client)
    let options = try await app.getRegistrationOptions.execute(
      flowSecret: started.secret, context: nil)
    let credential = authenticator.makeCredential(
      challenge: Data(options.options.challenge), userHandle: Data(options.options.user.id))
    let result = try await app.finishRegistration.execute(
      input: credential, flowSecret: started.secret, context: nil, userAgent: Self.userAgent,
      client: client)
    let issued = try require_(result.issuedSession)
    return Account(
      user: result.user, token: issued.token,
      context: AuthenticatedContext(user: result.user, session: issued.session),
      credentialID: result.passkey.id)
  }

  /// 保存済みのパスキーでサインインする
  public func signIn(userHandle: Data? = nil, credentialID: Data? = nil) async throws
    -> AuthenticationResult
  {
    let options = try await app.getAuthenticationOptions.execute()
    let assertion = try authenticator.getAssertion(
      challenge: Data(options.options.challenge), credentialID: credentialID,
      userHandle: userHandle)
    return try await app.finishAuthentication.execute(
      input: assertion, context: nil, ip: Self.ip, userAgent: Self.userAgent, client: .web)
  }

  /// メールでの本人確認で再認証し、入れ替わったセッションとトークンを返す
  public func reauthenticateIssuing(_ context: AuthenticatedContext) async throws -> IssuedSession {
    let (_, result) = try await verify(
      email: nil, purpose: .reauthentication, context: context)
    guard case .reauthenticated(let issued) = result else {
      throw HarnessError.unexpected("\(result)")
    }
    return issued
  }

  /// メールでの本人確認で再認証し、更新されたコンテキストを返す
  public func reauthenticate(_ context: AuthenticatedContext) async throws -> AuthenticatedContext {
    AuthenticatedContext(
      user: context.user, session: try await reauthenticateIssuing(context).session)
  }

  /// サインイン中の端末に新しいパスキーを追加する（再認証済みであること）
  public func addPasskey(_ context: AuthenticatedContext) async throws -> RegistrationResult {
    let options = try await app.getRegistrationOptions.execute(flowSecret: nil, context: context)
    let credential = authenticator.makeCredential(
      challenge: Data(options.options.challenge), userHandle: Data(options.options.user.id))
    return try await app.finishRegistration.execute(
      input: credential, flowSecret: nil, context: context, userAgent: Self.userAgent,
      client: .web)
  }

  /// メールで回復セッションを得る
  public func startRecovery(email: String) async throws -> IssuedSession {
    let (_, result) = try await verify(email: email, purpose: .recovery)
    guard case .recoverySession(let issued) = result else {
      throw HarnessError.unexpected("\(result)")
    }
    return issued
  }

  public func context(token: String, allowRecovery: Bool = false) async throws
    -> AuthenticatedContext
  {
    try await app.authenticateSession.execute(token: token, allowRecovery: allowRecovery)
  }
}

public enum HarnessError: Error {
  case missing(String)
  case unexpected(String)
}

/// Testing に依存しない #require 相当
public func require_<T>(
  _ value: T?, _ description: String = "value", file: StaticString = #file, line: UInt = #line
) throws -> T {
  guard let value else { throw HarnessError.missing("\(description) at \(file):\(line)") }
  return value
}
