import XCTest

/// アプリ側の `UITestScenario` に対応する起動条件
enum Scenario: String {
    case none
    case registered
    case signedIn
    case signedInWithOnePasskey
}

/// UI テストの基底クラス。フェイクのサーバーと認証器でアプリを起動する。
class PasskeyUITestCase: XCTestCase {
    static let email = "user@example.com"
    static let code = "123456"

    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func launch(_ scenario: Scenario, cancelsPasskey: Bool = false) {
        app = XCUIApplication()
        app.launchEnvironment["UI_TEST_SCENARIO"] = scenario.rawValue
        if cancelsPasskey { app.launchEnvironment["UI_TEST_CANCELS_PASSKEY"] = "1" }
        app.launch()
    }

    // MARK: - 要素

    @MainActor func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    @MainActor func text(_ label: String) -> XCUIElement {
        app.staticTexts[label].firstMatch
    }

    @MainActor func text(containing substring: String) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", substring)).firstMatch
    }

    @MainActor func tab(_ label: String) -> XCUIElement {
        app.tabBars.buttons[label].firstMatch
    }

    @MainActor func cell(containing label: String) -> XCUIElement {
        app.cells.containing(.staticText, identifier: label).firstMatch
    }

    // MARK: - 操作

    @MainActor func tap(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let element = element(identifier)
        assertExists(element, "\(identifier) が見つかりません", file: file, line: line)
        element.tap()
    }

    @MainActor func type(_ text: String, into identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        tap(identifier, file: file, line: line)
        element(identifier).typeText(text)
    }

    /// 本人確認のシートで、メールに届いたコードを入力して確認する
    @MainActor func reauthenticate(file: StaticString = #filePath, line: UInt = #line) {
        tap("reauthentication.sendCodeButton", file: file, line: line)
        type(Self.code, into: "reauthentication.codeTextField", file: file, line: line)
        tap("reauthentication.verifyButton", file: file, line: line)
    }

    @MainActor func swipeAction(_ action: String, onCellContaining label: String) {
        let cell = cell(containing: label)
        XCTAssertTrue(cell.waitForExistence(timeout: 5), "\(label) の行が見つかりません")
        cell.swipeLeft()
        let button = app.buttons[action].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "\(action) が見つかりません")
        button.tap()
    }

    // MARK: - 検証

    /// 要素が現れるまで待つ。List は画面外の行を持たないので、見つからなければ下へスクロールする
    @MainActor func assertExists(
        _ element: XCUIElement, timeout: TimeInterval = 5, _ message: String = "",
        file: StaticString = #filePath, line: UInt = #line
    ) {
        if element.waitForExistence(timeout: timeout) { return }
        let list = app.collectionViews.firstMatch
        for _ in 0..<4 where list.exists && !element.exists {
            list.swipeUp()
        }
        XCTAssertTrue(element.waitForExistence(timeout: 1), message, file: file, line: line)
    }

    @MainActor func assertDisappears(
        _ element: XCUIElement, timeout: TimeInterval = 5, _ message: String = "",
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let gone = element.waitForNonExistence(timeout: timeout)
        XCTAssertTrue(gone, message, file: file, line: line)
    }

    /// サインイン後のタブ画面が表示されている
    @MainActor func assertSignedIn(file: StaticString = #filePath, line: UInt = #line) {
        assertExists(tab("パスキー"), timeout: 10, "サインイン後の画面が表示されません", file: file, line: line)
    }

    /// サインイン画面が表示されている
    @MainActor func assertSignedOut(file: StaticString = #filePath, line: UInt = #line) {
        assertExists(element("signIn.signInButton"), timeout: 10, "サインイン画面が表示されません", file: file, line: line)
    }
}
