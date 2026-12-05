import SwiftUI

struct RecoveryScreen: View {
    @State private var viewModel: RecoveryViewModel

    init(onSignedIn: @escaping () -> Void) {
        _viewModel = State(initialValue: RecoveryViewModel(onSignedIn: onSignedIn))
    }

    var body: some View {
        RecoveryContent(
            step: viewModel.step,
            email: viewModel.email,
            code: viewModel.code,
            flowExpiresAt: viewModel.flowExpiresAt,
            isWorking: viewModel.isWorking,
            errorMessage: viewModel.errorMessage,
            send: viewModel.send
        )
    }
}
