import XCTest

final class SignUpUITests: PasskeyUITestCase {
    @MainActor
    private func openSignUpAndSendCode(to email: String = "new@example.com") {
        tap("signIn.signUpLink")
        type(email, into: "signUp.emailTextField")
        tap("signUp.sendButton")
        assertExists(element("verification.codeTextField"))
    }

    @MainActor
    func test_メール確認からパスキー作成までを通してサインアップできる() {
        launch(.none)

        openSignUpAndSendCode()
        type(Self.code, into: "verification.codeTextField")
        tap("verification.verifyButton")
        tap("signUp.createPasskeyButton")

        assertSignedIn()
        assertExists(text("新しいパスキー"))
        tab("アカウント").tap()
        assertExists(text(containing: "new@example.com"))
    }

    @MainActor
    func test_誤ったコードを入力するとエラーが表示されて先へ進めない() {
        launch(.none)

        openSignUpAndSendCode()
        type("000000", into: "verification.codeTextField")
        tap("verification.verifyButton")

        assertExists(text("コードが正しくありません"))
        XCTAssertFalse(element("signUp.createPasskeyButton").exists)
    }

    @MainActor
    func test_誤ったコードの後に正しいコードを入力すると先へ進める() {
        launch(.none)

        openSignUpAndSendCode()
        type("000000", into: "verification.codeTextField")
        tap("verification.verifyButton")
        assertExists(text("コードが正しくありません"))
        element("verification.codeTextField").clearAndType(Self.code)
        tap("verification.verifyButton")

        assertExists(element("signUp.createPasskeyButton"))
    }

    @MainActor
    func test_最初からやり直すとメールアドレス入力に戻る() {
        launch(.none)

        openSignUpAndSendCode()
        tap("signUp.startOverButton")

        assertExists(element("signUp.emailTextField"))
        XCTAssertFalse(element("verification.codeTextField").exists)
    }

    @MainActor
    func test_コードを再送しても確認コードの入力を続けられる() {
        launch(.none)

        openSignUpAndSendCode()
        tap("verification.resendButton")
        type(Self.code, into: "verification.codeTextField")
        tap("verification.verifyButton")

        assertExists(element("signUp.createPasskeyButton"))
    }

    @MainActor
    func test_パスキーの作成を取り消すとサインアップは完了しない() {
        launch(.none, cancelsPasskey: true)

        openSignUpAndSendCode()
        type(Self.code, into: "verification.codeTextField")
        tap("verification.verifyButton")
        tap("signUp.createPasskeyButton")

        XCTAssertFalse(tab("パスキー").waitForExistence(timeout: 2))
        assertExists(element("signUp.createPasskeyButton"))
    }

    @MainActor
    func test_既に使われているメールアドレスではアカウントを作成できない() {
        launch(.registered)

        openSignUpAndSendCode(to: Self.email)
        type(Self.code, into: "verification.codeTextField")
        tap("verification.verifyButton")
        tap("signUp.createPasskeyButton")

        assertExists(text(containing: "このメールアドレスのアカウントは既にあります"))
        XCTAssertFalse(tab("パスキー").exists)
    }
}

extension XCUIElement {
    /// 入力済みの文字を消してから入力する
    @MainActor
    func clearAndType(_ text: String) {
        tap()
        let current = value as? String ?? ""
        typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count) + text)
    }
}
