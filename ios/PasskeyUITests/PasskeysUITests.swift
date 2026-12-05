import XCTest

final class PasskeysUITests: PasskeyUITestCase {
    @MainActor
    func test_パスキーを追加すると一覧に表示される() {
        launch(.signedIn)
        assertSignedIn()

        tap("passkeys.addButton")
        reauthenticate()

        assertExists(text("新しいパスキー"))
        assertExists(text(containing: "パスキーを作成しました"))
    }

    @MainActor
    func test_パスキーの追加を取り消すと一覧は変わらない() {
        launch(.signedIn, cancelsPasskey: true)
        assertSignedIn()

        tap("passkeys.addButton")
        reauthenticate()

        XCTAssertFalse(text("新しいパスキー").waitForExistence(timeout: 2))
        XCTAssertTrue(text("YubiKey").exists)
    }

    @MainActor
    func test_パスキーの名前を変更できる() {
        launch(.signedIn)
        assertSignedIn()

        swipeAction("名前を変更", onCellContaining: "YubiKey")
        element("passkeys.renameTextField").clearAndType("仕事用キー")
        tap("passkeys.renameSaveButton")

        assertExists(text("仕事用キー"))
        assertDisappears(text("YubiKey"))
    }

    @MainActor
    func test_確認してパスキーを削除できる() {
        launch(.signedIn)
        assertSignedIn()

        swipeAction("削除", onCellContaining: "YubiKey")
        let alert = app.alerts["このパスキーを削除しますか？"]
        assertExists(alert)
        alert.buttons["パスキーを削除"].tap()

        assertDisappears(text("YubiKey"))
        assertExists(text(containing: "パスキーを削除しました"))
        XCTAssertTrue(text("iCloud キーチェーン").exists)
    }

    @MainActor
    func test_削除の確認でキャンセルするとパスキーは残る() {
        launch(.signedIn)
        assertSignedIn()

        swipeAction("削除", onCellContaining: "YubiKey")
        let alert = app.alerts["このパスキーを削除しますか？"]
        assertExists(alert)
        alert.buttons["キャンセル"].tap()

        assertDisappears(alert)
        XCTAssertTrue(text("YubiKey").exists)
    }

    @MainActor
    func test_最後の1つのパスキーは削除できない() {
        launch(.signedInWithOnePasskey)
        assertSignedIn()

        assertExists(text("別のパスキーを追加してから削除してください"))
        let cell = cell(containing: "iCloud キーチェーン")
        cell.swipeLeft()
        assertExists(app.buttons["名前を変更"])
        XCTAssertFalse(app.buttons["削除"].exists)
    }

    @MainActor
    func test_パスキーを追加した後に他のセッションをすべてサインアウトできる() {
        launch(.signedIn)
        assertSignedIn()
        XCTAssertFalse(element("passkeys.revokeOtherSessionsButton").exists)

        tap("passkeys.addButton")
        reauthenticate()
        assertExists(element("passkeys.revokeOtherSessionsButton"))
        element("passkeys.revokeOtherSessionsButton").tap()
        assertExists(text("他のセッションをすべてサインアウトしました。"))

        tab("セッション").tap()
        assertExists(text("この端末"))
        XCTAssertFalse(text("Mac").exists)
    }

    @MainActor
    func test_本人確認をキャンセルするとパスキーは追加されない() {
        launch(.signedIn)
        assertSignedIn()

        tap("passkeys.addButton")
        assertExists(element("reauthentication.sendCodeButton"))
        app.buttons["キャンセル"].tap()

        assertDisappears(element("reauthentication.sendCodeButton"))
        XCTAssertFalse(text("新しいパスキー").exists)
    }
}
