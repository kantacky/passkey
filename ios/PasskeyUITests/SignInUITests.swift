import XCTest

final class SignInUITests: PasskeyUITestCase {
    @MainActor
    func test_未サインインで起動するとサインイン画面が表示される() {
        launch(.registered)

        assertSignedOut()
        XCTAssertTrue(element("signIn.signUpLink").exists)
        XCTAssertTrue(element("signIn.recoveryLink").exists)
    }

    @MainActor
    func test_サインイン済みで起動するとパスキー一覧が表示される() {
        launch(.signedIn)

        assertSignedIn()
        assertExists(text("iCloud キーチェーン"))
        assertExists(text("YubiKey"))
    }

    @MainActor
    func test_登録済みのパスキーでサインインできる() {
        launch(.registered)

        tap("signIn.signInButton")

        assertSignedIn()
        assertExists(text("iCloud キーチェーン"))
    }

    @MainActor
    func test_パスキーの選択を取り消すとサインイン画面に留まりエラーも出ない() {
        launch(.registered, cancelsPasskey: true)

        tap("signIn.signInButton")

        assertExists(element("signIn.signInButton"))
        XCTAssertTrue(element("signIn.signInButton").isEnabled)
        XCTAssertFalse(tab("パスキー").waitForExistence(timeout: 2))
    }

    @MainActor
    func test_登録されていないパスキーではサインインできない() {
        launch(.none)

        tap("signIn.signInButton")

        assertExists(element("signIn.signInButton"))
        XCTAssertFalse(tab("パスキー").waitForExistence(timeout: 2))
    }
}
