import SwiftUI

struct MatchStatusBarView<RematchContent: View>: View {
    @Environment(GameViewModel.self) private var vm

    let accent: Color
    let onOpenLobby: () -> Void
    var onTapBar: (() -> Void)? = nil
    @ViewBuilder let rematchContent: () -> RematchContent

    @State private var didCopyRoomCode = false
    @State private var copyResetTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                leadingIndicator

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(primaryText)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)

                        if vm.mode == .ai && vm.isAIThinking && vm.replayIndex == nil {
                            ProgressView()
                                .controlSize(.mini)
                        }
                    }

                    Text(subtitleText)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                trailingBadge
            }

            if vm.mode == .pvp, vm.pvpRoom != nil {
                Divider()
                    .opacity(0.35)

                MatchClockView(vm: vm, accent: accent)

                if let error = vm.pvpMoveError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                if vm.gameOver, vm.replayIndex != nil {
                    rematchContent()
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .xiangqiGlass(RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(accent.opacity(0.22), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .contentShape(RoundedRectangle(cornerRadius: 22))
        .onTapGesture {
            if let onTapBar {
                onTapBar()
            } else if isWaitingForPvPOpponent {
                onOpenLobby()
            } else {
                vm.clearSelection()
            }
        }
        .onDisappear {
            copyResetTask?.cancel()
        }
    }

    @ViewBuilder
    private var leadingIndicator: some View {
        if vm.replayIndex != nil {
            Image(systemName: "clock.arrow.circlepath")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accent)
                .frame(width: 20, height: 20)
        } else {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.25))
                    .frame(width: 20, height: 20)

                Circle()
                    .fill(vm.turn == .red ? Color.red : Color(white: 0.25))
                    .overlay(Circle().stroke(.white.opacity(0.65), lineWidth: 1))
                    .frame(width: 12, height: 12)
            }
        }
    }

    private var primaryText: String {
        if let idx = vm.replayIndex {
            return "Đang xem lại \(idx)/\(vm.history.count)"
        }
        return vm.statusText
    }

    private var isWaitingForPvPOpponent: Bool {
        vm.mode == .pvp && (vm.pvpRoom == nil || vm.pvpRoom?.status == "waiting")
    }

    private var subtitleText: String {
        if !vm.history.isEmpty {
            return vm.openingName
        }
        switch vm.mode {
        case .ai:
            return "AI · \(AILevelInfo.title(for: vm.aiLevel))"
        case .local:
            return "Hai người chơi"
        case .pvp:
            return isWaitingForPvPOpponent ? "Chạm để mở phòng & chia sẻ mã" : "Trực tuyến"
        }
    }

    @ViewBuilder
    private var trailingBadge: some View {
        if vm.mode == .pvp, let rid = vm.pvpRoomId {
            Button {
                UIPasteboard.general.string = rid
                didCopyRoomCode = true
                copyResetTask?.cancel()
                copyResetTask = Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    guard !Task.isCancelled else { return }
                    didCopyRoomCode = false
                }
            } label: {
                Label(
                    didCopyRoomCode ? "Đã chép" : rid,
                    systemImage: didCopyRoomCode ? "checkmark" : "doc.on.doc"
                )
                .font(.caption.monospaced().bold())
                .foregroundStyle(accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(accent.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Sao chép mã phòng \(rid)")
        } else if vm.mode == .ai && vm.winStreak >= 2 {
            Label("\(vm.winStreak)", systemImage: "bolt.fill")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(accent.opacity(0.14), in: Capsule())
                .accessibilityLabel("Chuỗi \(vm.winStreak) trận thắng")
        } else {
            Text(vm.history.isEmpty ? "Bắt đầu" : "Nước \(vm.history.count)")
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(.primary.opacity(0.07), in: Capsule())
        }
    }
}
