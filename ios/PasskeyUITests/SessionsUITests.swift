import XCTest

final class SessionsUITests: PasskeyUITestCase {
    @MainActor
    private func openSessions() {
        launch(.signedIn)
        assertSignedIn()
        tab("セッション").tap()
        assertExists(text("Mac"))
    }

    @MainActor
    func test_この端末と他の端末のセッションが表示される() {
        openSessions()

        assertExists(text("iPhone"))
        assertExists(text("この端末"))
    }

    @MainActor
    func test_他の端末のセッションを失効できる() {
        openSessions()

        swipeAction("失効", onCellContaining: "Mac")

        assertDisappears(text("Mac"))
        assertExists(text("セッションを失効しました"))
        XCTAssertTrue(text("この端末").exists)
    }

    @MainActor
    func test_他のセッションをすべてサインアウトできる() {
        openSessions()

        tap("sessions.revokeOthersButton")

        assertDisappears(text("Mac"))
        assertExists(text("他のセッションをすべてサインアウトしました"))
    }
}
