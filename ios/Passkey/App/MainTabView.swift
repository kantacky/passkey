import SwiftUI

struct MainTabView: View {
    let model: AppModel
    let user: User

    var body: some View {
        TabView {
            PasskeysScreen(
                model: PasskeysViewModel(
                    api: model.api,
                    passkeyService: model.passkeyService,
                    signalService: model.signalService,
                    sessionStore: model.sessionStore
                )
            )
            .tabItem { Label("パスキー", systemImage: "key.fill") }

            SessionsScreen(
                model: SessionsViewModel(
                    api: model.api,
                    passkeyService: model.passkeyService,
                    sessionStore: model.sessionStore
                )
            )
            .tabItem { Label("セッション", systemImage: "laptopcomputer.and.iphone") }

            AccountScreen(
                model: AccountViewModel(
                    api: model.api,
                    passkeyService: model.passkeyService,
                    signalService: model.signalService,
                    sessionStore: model.sessionStore,
                    currentEmail: user.email,
                    userHandle: user.userHandle
                ),
                currentEmail: user.email,
                onSignOut: model.signOutButtonTapped,
                onAccountDeleted: model.accountDeleted
            )
            .tabItem { Label("アカウント", systemImage: "person.circle") }
        }
    }
}

#Preview {
    MainTabView(model: .preview(), user: .preview)
}
