import SwiftUI

struct RootView: View {
    let model: AppModel

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .unauthenticated:
                NavigationStack {
                    SignInScreen(
                        model: SignInViewModel(
                            api: model.api,
                            passkeyService: model.passkeyService,
                            signalService: model.signalService,
                            sessionStore: model.sessionStore
                        ),
                        onSignedIn: model.didReceiveSession
                    )
                }
            case .authenticated(let user):
                if user.kind == .recovery {
                    NavigationStack {
                        RecoveryCreatePasskeyScreen(
                            model: RecoveryCreatePasskeyViewModel(
                                api: model.api,
                                passkeyService: model.passkeyService,
                                sessionStore: model.sessionStore
                            ),
                            onCompleted: model.didReceiveSession
                        )
                    }
                } else {
                    MainTabView(model: model, user: user)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .passkeySessionExpired)) { _ in
            Task { await model.sessionExpired() }
        }
        .alert("メールのリンク", isPresented: universalLinkMessageIsPresented) {
            Button("OK") { model.universalLinkMessage = nil }
        } message: {
            Text(model.universalLinkMessage ?? "")
        }
    }

    private var universalLinkMessageIsPresented: Binding<Bool> {
        Binding(
            get: { model.universalLinkMessage != nil },
            set: { isPresented in
                if !isPresented { model.universalLinkMessage = nil }
            }
        )
    }
}

#Preview("読み込み中") {
    RootView(model: .preview(state: .loading))
}

#Preview("未サインイン") {
    RootView(model: .preview(state: .unauthenticated))
}

#Preview("サインイン済み") {
    RootView(model: .preview())
}
