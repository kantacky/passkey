public import Domain
public import Foundation
import Logging

/// 自分のパスキーの一覧
public struct ListPasskeysUseCase: Sendable {
  let repository: any AuthRepository
  let presenter: PasskeyPresenter

  public func execute(context: AuthenticatedContext) async throws -> [PasskeyPresentation] {
    guard context.session.kind == .normal else { throw AuthError.recoverySessionRestricted }
    return try await repository.passkeys(userID: context.user.id).map(presenter.present)
  }
}

/// パスキーに名前を付ける。nil で既定の名前に戻す
public struct RenamePasskeyUseCase: Sendable {
  static let maximumNameLength = 64

  let repository: any AuthRepository
  let presenter: PasskeyPresenter

  public func execute(credentialID: Data, name: String?, context: AuthenticatedContext)
    async throws -> PasskeyPresentation
  {
    guard context.session.kind == .normal else { throw AuthError.recoverySessionRestricted }
    if let name {
      guard !name.isEmpty, name.count <= Self.maximumNameLength else {
        throw AuthError.invalidRequest("名前は 1〜64 文字で指定してください")
      }
    }
    guard
      let passkey = try await repository.renamePasskey(
        userID: context.user.id, credentialID: credentialID, name: name)
    else {
      throw AuthError.notFound
    }
    return presenter.present(passkey)
  }
}

/// パスキーを削除する。最後の 1 件は消せない。残ったパスキーの ID を返す
public struct DeletePasskeyUseCase: Sendable {
  let repository: any AuthRepository
  let mailOutbox: any MailOutbox
  let mailComposer: MailComposer
  let events: SecurityEventLogger

  public func execute(credentialID: Data, context: AuthenticatedContext, country: String? = nil)
    async throws -> [Data]
  {
    guard context.session.kind == .normal else { throw AuthError.recoverySessionRestricted }
    switch try await repository.deletePasskeyIfNotLast(
      userID: context.user.id, credentialID: credentialID)
    {
    case .deleted(let remaining):
      events.record("passkey_deleted", ["user_id": "\(context.user.id.uuidString)"])
      await mailOutbox.enqueue(
        mailComposer.notification(
          email: context.user.email, operation: "パスキー削除",
          deviceLabel: context.session.deviceLabel, country: country))
      return remaining
    case .notFound: throw AuthError.notFound
    case .lastPasskey: throw AuthError.lastPasskey
    }
  }
}
