import SwiftUI

struct RecoveryCreatePasskeyScreen: View {
    @State private var viewModel: RecoveryCreatePasskeyViewModel

    init(onCompleted: @escaping () -> Void) {
        _viewModel = State(initialValue: RecoveryCreatePasskeyViewModel(onCompleted: onCompleted))
    }

    var body: some View {
        RecoveryCreatePasskeyContent(
            isCompleted: viewModel.isCompleted,
            existingPasskeys: viewModel.existingPasskeys,
            isWorking: viewModel.isWorking,
            errorMessage: viewModel.errorMessage,
            send: viewModel.send
        )
    }
}
