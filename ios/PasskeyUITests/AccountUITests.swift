import XCTest

final class AccountUITests: PasskeyUITestCase {
    @MainActor
    private func openAccount() {
        launch(.signedIn)
        assertSignedIn()
        tab("アカウント").tap()
        assertExists(text(containing: Self.email))
    }

    @MainActor
    private func sendEmailChangeCode() {
        type("changed@example.com", into: "account.newEmailTextField")
        tap("account.sendButton")
        reauthenticate()
        assertExists(element("account.codeTextField"))
    }

    @MainActor
    func test_サインアウトするとサインイン画面に戻る() {
        openAccount()

        tap("account.signOutButton")

        assertSignedOut()
    }

    @MainActor
    func test_サインアウト後に再起動してもサインイン画面のまま() {
        openAccount()
        tap("account.signOutButton")
        assertSignedOut()

        // 同じプロセス内のキーチェーンは消えるので、再起動後も未サインインになることを確かめる
        app.terminate()
        launch(.registered)

        assertSignedOut()
    }

    @MainActor
    func test_コードを確認してメールアドレスを変更できる() {
        openAccount()

        sendEmailChangeCode()
        type(Self.code, into: "account.codeTextField")
        tap("account.changeEmailButton")

        assertExists(text(containing: "changed@example.com"))
        assertExists(text(containing: "メールアドレスを変更しました"))
    }

    @MainActor
    func test_誤ったコードではメールアドレスを変更できない() {
        openAccount()

        sendEmailChangeCode()
        type("000000", into: "account.codeTextField")
        tap("account.changeEmailButton")

        assertExists(text("コードが正しくありません"))
        XCTAssertTrue(text(containing: Self.email).exists)
    }

    @MainActor
    func test_本人確認するとアカウントを削除できる() {
        openAccount()

        tap("account.deleteAccountButton")
        let alert = app.alerts["アカウントを削除しますか？"]
        assertExists(alert)
        alert.buttons["アカウントを削除"].tap()
        reauthenticate()

        assertSignedOut()
    }

    @MainActor
    func test_誤ったコードでは本人確認できない() {
        openAccount()

        tap("account.deleteAccountButton")
        app.alerts["アカウントを削除しますか？"].buttons["アカウントを削除"].tap()
        tap("reauthentication.sendCodeButton")
        type("000000", into: "reauthentication.codeTextField")
        tap("reauthentication.verifyButton")

        assertExists(text("コードが正しくありません"))
    }

    @MainActor
    func test_アカウント削除をキャンセルするとサインインしたまま() {
        openAccount()

        tap("account.deleteAccountButton")
        let alert = app.alerts["アカウントを削除しますか？"]
        assertExists(alert)
        alert.buttons["キャンセル"].tap()

        assertDisappears(alert)
        XCTAssertTrue(tab("アカウント").exists)
    }
}
