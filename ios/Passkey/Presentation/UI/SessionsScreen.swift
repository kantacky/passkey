import SwiftUI

struct SessionsScreen: View {
    @State private var viewModel = SessionsViewModel()

    var body: some View {
        SessionsContent(
            sessions: viewModel.sessions,
            isLoading: viewModel.isLoading,
            isWorking: viewModel.isWorking,
            errorMessage: viewModel.errorMessage,
            noticeMessage: viewModel.noticeMessage,
            send: { viewModel.send($0) }
        )
        .onAppear { viewModel.send(.onAppear) }
        .refreshable { await viewModel.send(.pulledToRefresh).value }
    }
}
