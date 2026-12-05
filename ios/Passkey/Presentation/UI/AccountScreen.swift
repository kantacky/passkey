import SwiftUI

struct AccountScreen: View {
    @State private var viewModel: AccountViewModel

    init(user: User, onSignedOut: @escaping () -> Void) {
        _viewModel = State(initialValue: AccountViewModel(user: user, onSignedOut: onSignedOut))
    }

    var body: some View {
        AccountContent(
            currentEmail: viewModel.currentEmail,
            newEmail: viewModel.newEmail,
            code: viewModel.code,
            emailChangeStep: viewModel.emailChangeStep,
            confirmationEmail: viewModel.confirmationEmail,
            showsDeleteConfirmation: viewModel.showsDeleteConfirmation,
            isWorking: viewModel.isWorking,
            errorMessage: viewModel.errorMessage,
            noticeMessage: viewModel.noticeMessage,
            send: viewModel.send
        )
    }
}
