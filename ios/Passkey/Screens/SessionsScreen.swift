import AuthenticationServices
import SwiftUI

struct SessionsScreen: View {
    @State var model: SessionsViewModel

    init(model: SessionsViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if model.isLoading {
                        ProgressView()
                    } else {
                        ForEach(model.sessions) { session in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(session.deviceLabel)
                                        .font(.headline)
                                    if session.current {
                                        Text("この端末")
                                            .font(.caption.bold())
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(.green.opacity(0.2), in: Capsule())
                                    }
                                }
                                LabeledContent("作成日時", value: session.createdAt, format: .dateTime)
                                LabeledContent(
                                    "最終アクセス", value: session.lastSeenAt, format: .dateTime)
                            }
                            .padding(.vertical, 4)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                if !session.current {
                                    Button("失効", systemImage: "xmark.circle", role: .destructive) {
                                        Task { await model.revokeButtonTapped(session) }
                                    }
                                    .disabled(model.isWorking)
                                }
                            }
                        }
                    }
                }

                Section {
                    Button("他のセッションをすべてサインアウト", role: .destructive) {
                        Task { await model.revokeOthersButtonTapped() }
                    }
                    .disabled(model.isWorking)
                }
                if let noticeMessage = model.noticeMessage {
                    Section {
                        Text(noticeMessage)
                            .foregroundStyle(.secondary)
                    }
                }
                if let errorMessage = model.errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                }
            }
            .navigationTitle("セッション")
            .task { await model.task() }
            .refreshable { await model.task() }
        }
    }
}

#Preview {
    SessionsScreen(
        model: SessionsViewModel(
            api: PreviewAPIClient(), passkeyService: PreviewPasskeyService(),
            sessionStore: PreviewSessionStore()))
}
