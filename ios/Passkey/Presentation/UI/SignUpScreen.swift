import SwiftUI

struct SignUpScreen: View {
    @State private var viewModel: SignUpViewModel

    init(onSignedIn: @escaping () -> Void) {
        _viewModel = State(initialValue: SignUpViewModel(onSignedIn: onSignedIn))
    }

    var body: some View {
        SignUpContent(
            step: viewModel.step,
            email: viewModel.email,
            code: viewModel.code,
            flowExpiresAt: viewModel.flowExpiresAt,
            isWorking: viewModel.isWorking,
            errorMessage: viewModel.errorMessage,
            send: viewModel.send
        )
        .onDisappear { viewModel.send(.onDisappear) }
    }
}
