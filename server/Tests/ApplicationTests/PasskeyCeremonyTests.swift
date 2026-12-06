import Domain
import Foundation
import Testing
import TestSupport
import WebAuthn

@testable import Application

@Suite("パスキーの登録")
struct RegistrationTests {
  let harness = AuthHarness()

  private func verifiedSignup(_ email: String = "user@example.com") async throws
    -> (EmailVerificationStartResult, RegistrationOptionsData)
  {
    let (started, _) = try await harness.verify(email: email, purpose: .signup)
    let options = try await harness.app.getRegistrationOptions.execute(
      flowSecret: started.secret, context: nil)
    return (started, options)
  }

  private func finish(
    _ options: RegistrationOptionsData, secret: String?,
    overrides: SoftwareAuthenticator.Overrides = .init(), credentialID: Data? = nil
  ) async throws -> RegistrationResult {
    let credential = harness.authenticator.makeCredential(
      challenge: Data(options.options.challenge), userHandle: Data(options.options.user.id),
      credentialID: credentialID, overrides: overrides)
    return try await harness.app.finishRegistration.execute(
      input: credential, flowSecret: secret, context: nil, userAgent: AuthHarness.userAgent,
      client: .web)
  }

  @Test("登録オプションは方針どおり")
  func options() async throws {
    let (_, options) = try await verifiedSignup()
    #expect(options.options.challenge.count == 32)
    #expect(options.options.user.id.count == 64)
    #expect(options.options.user.name == "user@example.com")
    #expect(options.options.publicKeyCredentialParameters.map(\.alg.rawValue) == [-8, -7, -257])
    #expect(options.options.authenticatorSelection?.userVerification == .required)
    #expect(options.options.authenticatorSelection?.residentKey == .required)
    #expect(options.excludeCredentials.isEmpty)
  }

  @Test("確認前のフローでは登録オプションを出さない")
  func optionsBeforeVerification() async throws {
    let started = try await harness.startVerification(email: "user@example.com", purpose: .signup)
    await #expect(throws: AuthError.self) {
      try await harness.app.getRegistrationOptions.execute(
        flowSecret: started.secret, context: nil)
    }
    await #expect(throws: AuthError.self) {
      try await harness.app.getRegistrationOptions.execute(flowSecret: nil, context: nil)
    }
  }

  @Test("新規登録でユーザー・パスキー・セッションができる")
  func signup() async throws {
    let (started, options) = try await verifiedSignup()
    let result = try await finish(options, secret: started.secret)
    let issued = try #require(result.issuedSession)
    #expect(result.user.email == "user@example.com")
    #expect(result.passkey.alg == -7)
    #expect(result.passkey.backupEligible)
    #expect(result.passkey.transports == ["internal", "hybrid"])
    #expect(issued.session.kind == .normal)
    #expect(issued.session.deviceLabel.contains("Safari"))
    #expect(try await harness.context(token: issued.token).user.id == result.user.id)
    #expect(
      try await harness.app.getEmailVerificationStatus.execute(
        id: started.id, secret: started.secret) == .consumed)
  }

  @Test("フローは一度しか使えない")
  func flowSingleUse() async throws {
    let (started, options) = try await verifiedSignup()
    _ = try await finish(options, secret: started.secret)
    await #expect(throws: AuthError.self) {
      try await harness.app.getRegistrationOptions.execute(
        flowSecret: started.secret, context: nil)
    }
  }

  @Test("チャレンジは一度しか使えない")
  func challengeSingleUse() async throws {
    let (started, options) = try await verifiedSignup()
    _ = try await finish(options, secret: started.secret)
    await #expect(throws: AuthError.invalidChallenge) {
      try await finish(options, secret: started.secret)
    }
  }

  @Test("期限切れのチャレンジは使えない")
  func challengeExpiry() async throws {
    let (started, options) = try await verifiedSignup()
    harness.clock.advance(by: 301)
    await #expect(throws: AuthError.self) {
      try await finish(options, secret: started.secret)
    }
  }

  @Test("フローシークレットが違うと登録できない")
  func wrongFlowSecret() async throws {
    let (_, options) = try await verifiedSignup()
    await #expect(throws: AuthError.invalidChallenge) {
      try await finish(options, secret: "wrong")
    }
  }

  @Test(
    "検証できない応答は拒否する",
    arguments: [
      SoftwareAuthenticator.Overrides(origin: "https://evil.example.com"),
      SoftwareAuthenticator.Overrides(clientDataType: "webauthn.get"),
      SoftwareAuthenticator.Overrides(crossOrigin: true),
      SoftwareAuthenticator.Overrides(challenge: Data(repeating: 1, count: 32)),
      SoftwareAuthenticator.Overrides(rpID: "evil.example.com"),
      SoftwareAuthenticator.Overrides(userVerified: false),
      SoftwareAuthenticator.Overrides(backupEligible: false, backupState: true),
      SoftwareAuthenticator.Overrides(attestationFormat: "packed"),
      SoftwareAuthenticator.Overrides(algorithm: -36),
    ])
  func rejectsInvalidAttestation(overrides: SoftwareAuthenticator.Overrides) async throws {
    let (started, options) = try await verifiedSignup()
    await #expect(throws: AuthError.self) {
      try await finish(options, secret: started.secret, overrides: overrides)
    }
  }

  @Test("登録済みのクレデンシャル ID は登録できない")
  func duplicateCredential() async throws {
    let credentialID = Data(repeating: 7, count: 16)
    let (started, options) = try await verifiedSignup("a@example.com")
    _ = try await finish(options, secret: started.secret, credentialID: credentialID)
    let (started2, options2) = try await verifiedSignup("b@example.com")
    await #expect(throws: AuthError.credentialExists) {
      try await finish(options2, secret: started2.secret, credentialID: credentialID)
    }
  }

  @Test("同じアドレスで並行して登録すると後のほうは emailTaken")
  func concurrentSignupSameEmail() async throws {
    let (startedA, optionsA) = try await verifiedSignup()
    harness.clock.advance(by: 61)
    // 先のフローは新しいフローで無効化されるため、無効化前にオプションを取っておく
    let (startedB, optionsB) = try await verifiedSignup()
    _ = try await finish(optionsB, secret: startedB.secret)
    await #expect(throws: AuthError.self) {
      try await finish(optionsA, secret: startedA.secret)
    }
  }

  @Test("パスキーの追加には新鮮な再認証が必要で、追加後は除外リストに載る")
  func addPasskey() async throws {
    let account = try await harness.signUp()
    harness.clock.advance(by: 301)
    await #expect(throws: AuthError.reauthenticationRequired) {
      try await harness.app.getRegistrationOptions.execute(
        flowSecret: nil, context: account.context)
    }
    let context = try await harness.reauthenticate(account.context)
    let options = try await harness.app.getRegistrationOptions.execute(
      flowSecret: nil, context: context)
    #expect(options.excludeCredentials.map { Data($0.id) } == [account.credentialID])
    #expect(Data(options.options.user.id) == account.user.userHandle)

    let added = try await harness.addPasskey(context)
    #expect(added.issuedSession == nil)
    #expect(try await harness.repository.passkeys(userID: account.user.id).count == 2)
    #expect(harness.outbox.messages(to: "user@example.com").contains { $0.text.contains("パスキー") })
  }

  @Test("別のセッション向けのチャレンジでは追加できない")
  func addPasskeyOtherSession() async throws {
    let account = try await harness.signUp()
    let context = try await harness.reauthenticate(account.context)
    let options = try await harness.app.getRegistrationOptions.execute(
      flowSecret: nil, context: context)
    let other = try await harness.signIn()
    let otherContext = try await harness.context(token: other.session.token)
    let credential = harness.authenticator.makeCredential(
      challenge: Data(options.options.challenge), userHandle: account.user.userHandle)
    await #expect(throws: AuthError.invalidChallenge) {
      try await harness.app.finishRegistration.execute(
        input: credential, flowSecret: nil, context: otherContext, userAgent: nil, client: .web)
    }
  }
}

@Suite("パスキーでのサインイン")
struct AuthenticationTests {
  let harness = AuthHarness()

  @Test("サインインで新しいセッションができ、署名カウンタが進む")
  func signIn() async throws {
    let account = try await harness.signUp()
    harness.clock.advance(by: 10)
    let result = try await harness.signIn()
    #expect(result.user.id == account.user.id)
    #expect(result.session.token != account.token)
    let passkey = try #require(
      try await harness.repository.passkey(credentialID: account.credentialID))
    #expect(passkey.signCount == 1)
    #expect(passkey.lastUsedAt == harness.clock.now)
    #expect(try await harness.repository.sessions(userID: account.user.id).count == 2)
  }

  @Test("オプションは UV 必須・許可リストなし")
  func options() async throws {
    let options = try await harness.app.getAuthenticationOptions.execute()
    #expect(options.options.challenge.count == 32)
    #expect(options.options.userVerification == .required)
    #expect(options.options.allowCredentials?.isEmpty ?? true)
  }

  @Test("未知のクレデンシャルは unknownCredential")
  func unknownCredential() async throws {
    _ = try await harness.signUp()
    let options = try await harness.app.getAuthenticationOptions.execute()
    let other = SoftwareAuthenticator(rpID: AuthHarness.rpID, origin: AuthHarness.origin)
    _ = other.makeCredential(challenge: Data(), userHandle: Data([1]))
    let assertion = try other.getAssertion(challenge: Data(options.options.challenge))
    await #expect(throws: AuthError.unknownCredential) {
      try await harness.app.finishAuthentication.execute(
        input: assertion, context: nil, ip: AuthHarness.ip, userAgent: nil, client: .web)
    }
  }

  @Test("userHandle が持ち主と違えば失敗する")
  func userHandleMismatch() async throws {
    _ = try await harness.signUp()
    let options = try await harness.app.getAuthenticationOptions.execute()
    var assertion = try harness.authenticator.getAssertion(
      challenge: Data(options.options.challenge))
    assertion.userHandle = Data(repeating: 9, count: 64)
    await #expect(throws: AuthError.verificationFailed) {
      try await harness.app.finishAuthentication.execute(
        input: assertion, context: nil, ip: AuthHarness.ip, userAgent: nil, client: .web)
    }
  }

  @Test("署名が改ざんされていれば失敗する")
  func tamperedSignature() async throws {
    _ = try await harness.signUp()
    let options = try await harness.app.getAuthenticationOptions.execute()
    var assertion = try harness.authenticator.getAssertion(
      challenge: Data(options.options.challenge))
    assertion.authenticatorData[assertion.authenticatorData.count - 1] ^= 0xff
    await #expect(throws: AuthError.verificationFailed) {
      try await harness.app.finishAuthentication.execute(
        input: assertion, context: nil, ip: AuthHarness.ip, userAgent: nil, client: .web)
    }
  }

  @Test(
    "検証できないアサーションは拒否する",
    arguments: [
      SoftwareAuthenticator.Overrides(origin: "https://evil.example.com"),
      SoftwareAuthenticator.Overrides(clientDataType: "webauthn.create"),
      SoftwareAuthenticator.Overrides(rpID: "evil.example.com"),
      SoftwareAuthenticator.Overrides(userVerified: false),
      SoftwareAuthenticator.Overrides(backupEligible: false, backupState: false),
    ])
  func rejectsInvalidAssertion(overrides: SoftwareAuthenticator.Overrides) async throws {
    _ = try await harness.signUp()
    let options = try await harness.app.getAuthenticationOptions.execute()
    let assertion = try harness.authenticator.getAssertion(
      challenge: Data(options.options.challenge), overrides: overrides)
    await #expect(throws: AuthError.self) {
      try await harness.app.finishAuthentication.execute(
        input: assertion, context: nil, ip: AuthHarness.ip, userAgent: nil, client: .web)
    }
  }

  @Test("登録用のチャレンジではサインインできない")
  func wrongChallengePurpose() async throws {
    let account = try await harness.signUp()
    let context = try await harness.reauthenticate(account.context)
    let options = try await harness.app.getRegistrationOptions.execute(
      flowSecret: nil, context: context)
    let assertion = try harness.authenticator.getAssertion(
      challenge: Data(options.options.challenge))
    await #expect(throws: AuthError.invalidChallenge) {
      try await harness.app.finishAuthentication.execute(
        input: assertion, context: nil, ip: AuthHarness.ip, userAgent: nil, client: .web)
    }
  }

  @Test("署名カウンタが戻ると異常として記録するが、サインインは通す")
  func signCountAnomaly() async throws {
    let account = try await harness.signUp()
    let options = try await harness.app.getAuthenticationOptions.execute()
    _ = try await harness.signIn()  // signCount 1
    let replay = try harness.authenticator.getAssertion(
      challenge: Data(options.options.challenge), overrides: .init(signCount: 1))
    _ = try await harness.app.finishAuthentication.execute(
      input: replay, context: nil, ip: AuthHarness.ip, userAgent: nil, client: .web)
    let passkey = try #require(
      try await harness.repository.passkey(credentialID: account.credentialID))
    #expect(passkey.signCountAnomalyAt == harness.clock.now)
  }

  @Test("サインイン中にサインインし直すと古いセッションは消える")
  func replacesCurrentSession() async throws {
    let account = try await harness.signUp()
    let options = try await harness.app.getAuthenticationOptions.execute()
    let assertion = try harness.authenticator.getAssertion(
      challenge: Data(options.options.challenge))
    _ = try await harness.app.finishAuthentication.execute(
      input: assertion, context: account.context, ip: AuthHarness.ip, userAgent: nil,
      client: .web)
    await #expect(throws: AuthError.unauthenticated) {
      try await harness.context(token: account.token)
    }
  }

  @Test("同じ IP から 30 回を超えて失敗するとレート制限する")
  func failureRateLimit() async throws {
    _ = try await harness.signUp()
    var lastError: AuthError?
    for _ in 0..<31 {
      let options = try await harness.app.getAuthenticationOptions.execute()
      var assertion = try harness.authenticator.getAssertion(
        challenge: Data(options.options.challenge))
      assertion.signature = Data([0])
      do {
        _ = try await harness.app.finishAuthentication.execute(
          input: assertion, context: nil, ip: AuthHarness.ip, userAgent: nil, client: .web)
      } catch let error as AuthError {
        lastError = error
      }
    }
    #expect(lastError?.code == "rate_limited")
  }
}
