import SwiftUI

struct CoachChatSheet: View {
    @Environment(GameViewModel.self) private var vm
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var inputText = ""
    @State private var submittedText: String?

    private var accent: Color {
        vm.visualTheme.accentColor(for: colorScheme)
    }

    private enum ScrollTarget { case latest }

    private let coachChips = [
        "Gợi ý nước đi",
        "Đánh giá thế cờ",
        "Nước vừa rồi ổn không?",
        "Pháo đầu là gì?"
    ]

    private let pvpChips = [
        "Gợi ý nước đi",
        "Đánh giá thế cờ",
        "Nước đi vừa rồi ổn không?"
    ]

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(vm.chatMessages) { message in
                            chatBubble(message)
                        }
                        if vm.isCoachTyping {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Huấn luyện viên đang phân tích…")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Color.clear.frame(height: 1)
                            .id(ScrollTarget.latest)
                            .accessibilityHidden(true)
                    }
                    .padding()
                }
                .defaultScrollAnchor(.bottom, for: .initialOffset)
                .scrollDismissesKeyboard(.never)
                .onChange(of: vm.chatMessages.last?.id) {
                    proxy.scrollTo(ScrollTarget.latest, anchor: .bottom)
                }
                .onChange(of: vm.isCoachTyping) {
                    if vm.isCoachTyping {
                        proxy.scrollTo(ScrollTarget.latest, anchor: .bottom)
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    composer
                }
            }
            .navigationTitle(vm.mode == .pvp ? "Chat Phòng PvP" : "Huấn Luyện Viên")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Đóng")
                }
            }
        }
        .onChange(of: vm.pvpChatError) {
            if vm.pvpChatError != nil, inputText.isEmpty, let submittedText {
                inputText = submittedText
            }
        }
        .presentationDetents([.medium, .large])
        .presentationContentInteraction(.scrolls)
    }

    private var isSending: Bool { vm.mode == .pvp && vm.pendingPvpChat != nil }

    private var composer: some View {
        VStack(spacing: 8) {
            if vm.mode == .pvp, let error = vm.pvpChatError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 12)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(vm.mode == .pvp ? pvpChips : coachChips, id: \.self) { chip in
                        Button(chip) {
                            submittedText = nil
                            if vm.mode == .pvp {
                                vm.sendPrivateCoachPrompt(chip)
                            } else {
                                vm.sendChatMessage(chip)
                            }
                        }
                            .font(.caption.weight(.medium))
                            .buttonStyle(.glass)
                            .disabled(isSending || vm.isCoachTyping)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)

            HStack(spacing: 8) {
                TextField(
                    vm.mode == .pvp ? "Nhắn cho đối thủ…" : "Hỏi về thế cờ…",
                    text: $inputText, axis: .vertical
                )
                .lineLimit(1...4)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .capsule)

                Button(action: send) {
                    Label("Gửi", systemImage: "arrow.up")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 28, minHeight: 28)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .disabled(isSending || inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 12)
        }
        .padding(.vertical, 8)
    }

    private func send() {
        let message = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return }
        inputText = ""
        submittedText = vm.mode == .pvp ? message : nil
        vm.sendChatMessage(message)
    }

    @ViewBuilder
    private func chatBubble(_ msg: ChatMessage) -> some View {
        let isUser = msg.sender == .user
        HStack {
            if isUser { Spacer(minLength: 40) }
            VStack(alignment: isUser ? .trailing : .leading, spacing: 4) {
                if msg.isPrivateCoach {
                    Label(
                        msg.sender == .coach ? "Cố vấn • Riêng tư" : "Hỏi Cố vấn • Riêng tư",
                        systemImage: "sparkles"
                    )
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accent)
                } else if vm.mode == .pvp, msg.sender == .opponent || msg.sender == .user,
                          let name = msg.senderName, !name.isEmpty {
                    Text(name)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Text(.init(msg.text))
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        isUser
                            ? AnyShapeStyle(accent.opacity(0.35))
                            : AnyShapeStyle(.ultraThinMaterial)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                if vm.pendingPvpChat?.id == msg.id {
                    Text("Đang gửi…")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if msg.suggestedMove != nil {
                    Button {
                        dismiss()
                    } label: {
                        Label("Xem mũi tên trên bàn cờ", systemImage: "arrow.up.right.circle")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.glass)
                }
            }
            if !isUser { Spacer(minLength: 40) }
        }
    }
}
