import SwiftUI

struct RootScreen: View {
    @State private var viewModel = RootViewModel()

    var body: some View {
        RootContent(
            state: viewModel.state,
            emailLinkMessage: viewModel.emailLinkMessage,
            send: viewModel.send
        )
        .onAppear { viewModel.send(.onAppear) }
        .onOpenURL { viewModel.send(.urlOpened($0)) }
    }
}
