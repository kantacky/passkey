public import Domain
public import Foundation
public import Logging
import WebAuthn

/// Application 層の組み立て。外側（Presentation・App）はこれを通してユースケースを使う
public struct AuthApplication: Sendable {
  public let configuration: AuthConfiguration

  public let authenticateSession: AuthenticateSessionUseCase
  public let startEmailVerification: StartEmailVerificationUseCase
  public let getEmailVerificationStatus: GetEmailVerificationStatusUseCase
  public let verifyEmail: VerifyEmailUseCase
  public let getRegistrationOptions: GetRegistrationOptionsUseCase
  public let finishRegistration: FinishRegistrationUseCase
  public let getAuthenticationOptions: GetAuthenticationOptionsUseCase
  public let finishAuthentication: FinishAuthenticationUseCase
  public let listSessions: ListSessionsUseCase
  public let signOut: SignOutUseCase
  public let revokeSession: RevokeSessionUseCase
  public let revokeOtherSessions: RevokeOtherSessionsUseCase
  public let deleteAccount: DeleteAccountUseCase
  public let listPasskeys: ListPasskeysUseCase
  public let renamePasskey: RenamePasskeyUseCase
  public let deletePasskey: DeletePasskeyUseCase
  public let cleanupExpiredRecords: CleanupExpiredRecordsUseCase

  public init(
    repository: any AuthRepository,
    mailOutbox: any MailOutbox,
    configuration: AuthConfiguration,
    aaguidCatalog: AAGUIDCatalog = AAGUIDCatalog(entries: [:]),
    logger: Logger = Logger(label: "passkey.application"),
    now: @escaping @Sendable () -> Date = { Date() }
  ) {
    self.configuration = configuration
    let webAuthn = WebAuthnManager(
      configuration: .init(
        relyingPartyID: configuration.rpID,
        relyingPartyName: configuration.rpName,
        relyingPartyOrigin: configuration.origin
      )
    )
    let events = SecurityEventLogger(logger: logger)
    let rateLimiter = RateLimiter(repository: repository)
    let reauthentication = ReauthenticationPolicy(configuration: configuration, now: now)
    let sessionIssuer = SessionIssuer(configuration: configuration, now: now)
    let mailComposer = MailComposer(configuration: configuration, now: now)
    let presenter = PasskeyPresenter(catalog: aaguidCatalog)
    let challengeVerifier = WebAuthnChallengeVerifier(
      configuration: configuration, repository: repository, now: now)

    authenticateSession = AuthenticateSessionUseCase(
      repository: repository, configuration: configuration, now: now)
    startEmailVerification = StartEmailVerificationUseCase(
      repository: repository, mailOutbox: mailOutbox, configuration: configuration,
      rateLimiter: rateLimiter, reauthentication: reauthentication, mailComposer: mailComposer,
      events: events, now: now)
    getEmailVerificationStatus = GetEmailVerificationStatusUseCase(
      repository: repository, now: now)
    verifyEmail = VerifyEmailUseCase(
      repository: repository, mailOutbox: mailOutbox, configuration: configuration,
      rateLimiter: rateLimiter, sessionIssuer: sessionIssuer, mailComposer: mailComposer,
      events: events, now: now)
    getRegistrationOptions = GetRegistrationOptionsUseCase(
      repository: repository, webAuthn: webAuthn, configuration: configuration,
      reauthentication: reauthentication, now: now)
    finishRegistration = FinishRegistrationUseCase(
      repository: repository, mailOutbox: mailOutbox, webAuthn: webAuthn,
      configuration: configuration, challengeVerifier: challengeVerifier,
      reauthentication: reauthentication, sessionIssuer: sessionIssuer,
      mailComposer: mailComposer, presenter: presenter, events: events, now: now)
    getAuthenticationOptions = GetAuthenticationOptionsUseCase(
      repository: repository, webAuthn: webAuthn, configuration: configuration, now: now)
    finishAuthentication = FinishAuthenticationUseCase(
      repository: repository, webAuthn: webAuthn, configuration: configuration,
      challengeVerifier: challengeVerifier, sessionIssuer: sessionIssuer,
      rateLimiter: rateLimiter, events: events, now: now)
    listSessions = ListSessionsUseCase(repository: repository)
    signOut = SignOutUseCase(repository: repository, events: events)
    revokeSession = RevokeSessionUseCase(repository: repository, events: events)
    revokeOtherSessions = RevokeOtherSessionsUseCase(repository: repository, events: events)
    deleteAccount = DeleteAccountUseCase(
      repository: repository, mailOutbox: mailOutbox, reauthentication: reauthentication,
      mailComposer: mailComposer, events: events)
    listPasskeys = ListPasskeysUseCase(repository: repository, presenter: presenter)
    renamePasskey = RenamePasskeyUseCase(repository: repository, presenter: presenter)
    deletePasskey = DeletePasskeyUseCase(
      repository: repository, mailOutbox: mailOutbox, mailComposer: mailComposer, events: events)
    cleanupExpiredRecords = CleanupExpiredRecordsUseCase(
      repository: repository, configuration: configuration, now: now)
  }
}
