import SwiftUI

struct SignInScreen: View {
    @State private var viewModel: SignInViewModel
    private let onSignedIn: () -> Void

    init(onSignedIn: @escaping () -> Void) {
        _viewModel = State(initialValue: SignInViewModel(onSignedIn: onSignedIn))
        self.onSignedIn = onSignedIn
    }

    var body: some View {
        SignInContent(
            isSigningIn: viewModel.isSigningIn,
            errorMessage: viewModel.errorMessage,
            onSignedIn: onSignedIn,
            send: viewModel.send
        )
        .onAppear { viewModel.send(.onAppear) }
        .onDisappear { viewModel.send(.onDisappear) }
    }
}
