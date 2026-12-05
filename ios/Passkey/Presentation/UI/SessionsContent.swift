import SwiftUI

struct SessionsContent: View {
    let sessions: [UserSession]
    let isLoading: Bool
    let isWorking: Bool
    let errorMessage: String?
    let noticeMessage: String?
    let send: (SessionsViewModel.Action) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if isLoading {
                        ProgressView()
                    } else {
                        ForEach(sessions) { session in
                            row(session)
                        }
                    }
                }

                Section {
                    Button("他のセッションをすべてサインアウト", role: .destructive) {
                        send(.revokeOthersButtonTapped)
                    }
                    .disabled(isWorking)
                    .accessibilityIdentifier("sessions.revokeOthersButton")
                }
                if let noticeMessage {
                    Section {
                        Text(noticeMessage)
                            .foregroundStyle(.secondary)
                    }
                }
                if let errorMessage {
                    Section {
                        ErrorMessageText(message: errorMessage)
                    }
                }
            }
            .navigationTitle("セッション")
        }
    }

    private func row(_ session: UserSession) -> some View {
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
            LabeledContent("最終アクセス", value: session.lastSeenAt, format: .dateTime)
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !session.current {
                Button("失効", systemImage: "xmark.circle", role: .destructive) {
                    send(.revokeButtonTapped(session))
                }
                .disabled(isWorking)
            }
        }
    }
}

#Preview {
    SessionsContent(
        sessions: PreviewData.sessions, isLoading: false, isWorking: false, errorMessage: nil,
        noticeMessage: nil, send: { _ in })
}
