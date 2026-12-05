import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("SessionsViewModel")
@MainActor
struct SessionsViewModelTests {
    static let otherID = UUID(uuidString: "55555555-5555-5555-5555-555555555555")!

    @Test("表示するとセッション一覧を読み込む")
    func load() async {
        let env = TestEnvironment.signedIn()
        env.server.stub("GET", "/sessions", json: Fixture.sessions(Fixture.session()))
        await env.run {
            let viewModel = SessionsViewModel()
            await viewModel.send(.onAppear).value
            #expect(viewModel.sessions.map(\.id) == [Fixture.sessionID])
            #expect(!viewModel.isLoading)
        }
    }

    @Test("読み込みに失敗するとエラーを表示する")
    func loadFailure() async {
        let env = TestEnvironment.signedIn()
        env.server.stubError("GET", "/sessions", status: 500, code: "internal")
        await env.run {
            let viewModel = SessionsViewModel()
            await viewModel.send(.pulledToRefresh).value
            #expect(viewModel.errorMessage == "セッション一覧を読み込めませんでした")
        }
    }

    @Test("セッションを失効させると一覧を更新して完了を伝える")
    func revoke() async {
        let env = TestEnvironment.signedIn()
        env.server.stub("DELETE", "/sessions/\(Self.otherID.uuidString)", .noContent)
        env.server.stub("GET", "/sessions", json: Fixture.sessions(Fixture.session()))
        let other = UserSession(
            id: Self.otherID, deviceLabel: "Mac", createdAt: .distantPast,
            lastSeenAt: .distantPast, current: false)
        await env.run {
            let viewModel = SessionsViewModel()
            await viewModel.send(.revokeButtonTapped(other)).value
            #expect(viewModel.sessions.map(\.id) == [Fixture.sessionID])
            #expect(viewModel.noticeMessage == "セッションを失効しました")
            #expect(!viewModel.isWorking)
        }
    }

    @Test("他のセッションをすべてサインアウトすると一覧を更新して完了を伝える")
    func revokeOthers() async {
        let env = TestEnvironment.signedIn()
        env.server.stub("POST", "/sessions/revoke-others", .noContent)
        env.server.stub("GET", "/sessions", json: Fixture.sessions(Fixture.session()))
        await env.run {
            let viewModel = SessionsViewModel()
            await viewModel.send(.revokeOthersButtonTapped).value
            #expect(viewModel.noticeMessage == "他のセッションをすべてサインアウトしました")
        }
    }

    @Test("失効に失敗するとエラーを表示する")
    func revokeFailure() async {
        let env = TestEnvironment.signedIn()
        env.server.stubError("POST", "/sessions/revoke-others", status: 500, code: "internal")
        await env.run {
            let viewModel = SessionsViewModel()
            await viewModel.send(.revokeOthersButtonTapped).value
            #expect(viewModel.errorMessage == "操作を完了できませんでした。もう一度お試しください。")
            #expect(viewModel.noticeMessage == nil)
        }
    }

    @Test("再認証を取り消してもエラーを表示しない")
    func reauthenticationCancelled() async {
        let env = TestEnvironment.signedIn()
        env.authenticator.setModalAssertionOutcome(.fail(PasskeyAuthorizationError.cancelled))
        env.server.stubError("POST", "/sessions/revoke-others", status: 403, code: "reauthentication_required")
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)
        await env.run {
            let viewModel = SessionsViewModel()
            await viewModel.send(.revokeOthersButtonTapped).value
            #expect(viewModel.errorMessage == nil)
        }
    }
}
