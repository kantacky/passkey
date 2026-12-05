import XCTest

final class RecoveryUITests: PasskeyUITestCase {
    @MainActor
    private func verifyRecoveryEmail() {
        tap("signIn.recoveryLink")
        type(Self.email, into: "recovery.emailTextField")
        tap("recovery.sendButton")
        type(Self.code, into: "verification.codeTextField")
        tap("verification.verifyButton")
    }

    @MainActor
    func test_メール確認と新しいパスキーの作成でアカウントを回復できる() {
        launch(.registered)

        verifyRecoveryEmail()
        tap("recoveryCreatePasskey.createPasskeyButton")
        assertExists(text("アカウント回復が完了しました"))
        tap("recoveryCreatePasskey.continueButton")

        assertSignedIn()
        assertExists(text("新しいパスキー"))
    }

    @MainActor
    func test_回復セッションでは新しいパスキーの作成画面が表示される() {
        launch(.registered)

        verifyRecoveryEmail()

        assertExists(element("recoveryCreatePasskey.createPasskeyButton"))
        XCTAssertFalse(tab("パスキー").exists)
    }

    @MainActor
    func test_パスキーの作成を取り消すと回復は完了せず作成画面に留まる() {
        launch(.registered, cancelsPasskey: true)

        verifyRecoveryEmail()
        tap("recoveryCreatePasskey.createPasskeyButton")

        assertExists(element("recoveryCreatePasskey.createPasskeyButton"))
        XCTAssertFalse(text("アカウント回復が完了しました").waitForExistence(timeout: 2))
        XCTAssertFalse(element("recoveryCreatePasskey.continueButton").exists)
    }

    @MainActor
    func test_誤ったコードでは回復できない() {
        launch(.registered)

        tap("signIn.recoveryLink")
        type(Self.email, into: "recovery.emailTextField")
        tap("recovery.sendButton")
        type("000000", into: "verification.codeTextField")
        tap("verification.verifyButton")

        assertExists(text("コードが正しくありません"))
        XCTAssertFalse(element("recoveryCreatePasskey.createPasskeyButton").exists)
    }

    @MainActor
    func test_最初からやり直すとメールアドレス入力に戻る() {
        launch(.registered)

        tap("signIn.recoveryLink")
        type(Self.email, into: "recovery.emailTextField")
        tap("recovery.sendButton")
        tap("recovery.startOverButton")

        assertExists(element("recovery.emailTextField"))
        XCTAssertFalse(element("verification.codeTextField").exists)
    }
}
