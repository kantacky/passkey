import SwiftUI

struct PasskeysScreen: View {
    @State private var viewModel = PasskeysViewModel()

    var body: some View {
        PasskeysContent(
            passkeys: viewModel.passkeys,
            isLoading: viewModel.isLoading,
            isWorking: viewModel.isWorking,
            errorMessage: viewModel.errorMessage,
            noticeMessage: viewModel.noticeMessage,
            deletionCandidate: viewModel.deletionCandidate,
            renameCandidate: viewModel.renameCandidate,
            renameText: viewModel.renameText,
            showsRevokeOtherSessions: viewModel.showsRevokeOtherSessions,
            send: { viewModel.send($0) }
        )
        .reauthenticationSheet(viewModel.reauthentication)
        .onAppear { viewModel.send(.onAppear) }
        .refreshable { await viewModel.send(.pulledToRefresh)?.value }
    }
}
