import SwiftUI

struct MainTabContent: View {
    let user: User
    let onSignedOut: () -> Void

    var body: some View {
        TabView {
            PasskeysScreen()
                .tabItem { Label("パスキー", systemImage: "key.fill") }

            SessionsScreen()
                .tabItem { Label("セッション", systemImage: "laptopcomputer.and.iphone") }

            AccountScreen(user: user, onSignedOut: onSignedOut)
                .tabItem { Label("アカウント", systemImage: "person.circle") }
        }
    }
}
