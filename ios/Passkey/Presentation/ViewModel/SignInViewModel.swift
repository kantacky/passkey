import Dependencies
import Foundation
import Observation

@Observable
final class SignInViewModel {
    enum Action {
        case onAppear
        case onDisappear
        case signInButtonTapped
    }

    /// AutoFill のチャレンジが失効する前に取り直す間隔
    private static let autoFillRefreshInterval: Duration = .seconds(240)

    private(set) var isSigningIn = false
    private(set) var errorMessage: String?

    @ObservationIgnored
    @Dependency(\.signInWithPasskeyUseCase) private var signInWithPasskeyUseCase
    @ObservationIgnored
    @Dependency(\.cancelPasskeyRequestUseCase) private var cancelPasskeyRequestUseCase
    @ObservationIgnored
    @Dependency(\.continuousClock) private var clock
    @ObservationIgnored
    private var autoFillTask: Task<Void, Never>?
    @ObservationIgnored
    private var hasPresentedOnAppear = false
    @ObservationIgnored
    private let onSignedIn: () -> Void

    init(onSignedIn: @escaping () -> Void) {
        self.onSignedIn = onSignedIn
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            // 初めて表示したときはすぐにパスキーのダイアログを出す
            if hasPresentedOnAppear {
                startAutoFill()
            } else {
                hasPresentedOnAppear = true
                Task { await signInWithModal() }
            }
        case .onDisappear:
            stopAutoFill()
        case .signInButtonTapped:
            Task { await signInWithModal() }
        }
    }

    private func signInWithModal() async {
        // モーダルの表示で、表示中の AutoFill のリクエストは取り消される
        autoFillTask?.cancel()
        autoFillTask = nil
        isSigningIn = true
        defer { isSigningIn = false }
        do {
            try await signInWithPasskeyUseCase.execute(.modal)
            onSignedIn()
        } catch {
            present(error)
            startAutoFill()
        }
    }

    private func startAutoFill() {
        autoFillTask?.cancel()
        autoFillTask = Task {
            while !Task.isCancelled {
                let signIn = Task { await signInWithAutoFill() }
                try? await clock.sleep(for: Self.autoFillRefreshInterval)
                signIn.cancel()
                guard !Task.isCancelled else { return }
                await cancelPasskeyRequestUseCase.execute()
            }
        }
    }

    private func stopAutoFill() {
        autoFillTask?.cancel()
        autoFillTask = nil
        Task { await cancelPasskeyRequestUseCase.execute() }
    }

    private func signInWithAutoFill() async {
        do {
            try await signInWithPasskeyUseCase.execute(.autoFill)
            autoFillTask?.cancel()
            autoFillTask = nil
            onSignedIn()
        } catch {
            guard !Task.isCancelled else { return }
            present(error)
        }
    }

    private func present(_ error: any Error) {
        if case PasskeyAuthorizationError.cancelled = error { return }
        if let apiError = error as? APIError {
            switch apiError.errorCode {
            case "unknown_credential":
                errorMessage = "このパスキーは使えません。削除されたパスキーです。別のパスキーを選ぶか、アカウントを回復してください。"
            case "invalid_challenge":
                errorMessage = "時間切れです。もう一度お試しください。"
            case "rate_limited":
                errorMessage = "しばらく待ってから再試行してください。"
            default:
                errorMessage = apiError.errorDescription
            }
        } else {
            errorMessage = "サインインできませんでした。もう一度お試しください。"
        }
    }
}
