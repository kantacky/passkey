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
    func test_メールアドレスを再入力するとアカウントを削除できる() {
        openAccount()

        tap("account.deleteAccountButton")
        let alert = app.alerts["アカウントを削除しますか？"]
        assertExists(alert)
        let deleteButton = alert.buttons["アカウントを削除"]
        XCTAssertFalse(deleteButton.isEnabled)
        let field = alert.textFields.firstMatch
        field.tap()
        field.typeText(Self.email)
        XCTAssertTrue(deleteButton.isEnabled)
        deleteButton.tap()

        assertSignedOut()
    }

    @MainActor
    func test_異なるメールアドレスでは削除ボタンが押せない() {
        openAccount()

        tap("account.deleteAccountButton")
        let alert = app.alerts["アカウントを削除しますか？"]
        assertExists(alert)
        let field = alert.textFields.firstMatch
        field.tap()
        field.typeText("other@example.com")

        XCTAssertFalse(alert.buttons["アカウントを削除"].isEnabled)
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
