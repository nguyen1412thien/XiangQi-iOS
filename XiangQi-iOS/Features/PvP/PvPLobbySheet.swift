import SwiftUI

struct PvPLobbySheet: View {
    @Environment(GameViewModel.self) private var vm
    @Environment(\.dismiss) private var dismiss

    let isReplacingGame: Bool
    let onEnterRoom: () -> Void
    let onLeaveRoom: () -> Void

    @State private var actionToConfirm: RoomAction?
    @State private var hostSide: SidePreference = .random
    @State private var gameTimeSec = "600"
    @State private var moveTimeoutSec = "60"
    @State private var joinCode = ""
    @State private var pendingAction: RoomAction?
    @State private var didCopyCode = false

    private enum RoomAction { case create, join, leave }

    var body: some View {
        @Bindable var bindableVM = vm

        NavigationStack {
            Form {
                if let rid = vm.pvpRoomId, vm.mode == .pvp {
                    Section("Phòng hiện tại") {
                        HStack {
                            Text("Mã phòng")
                            Spacer()
                            Text(rid)
                                .font(.title3.monospaced().bold())
                                .textSelection(.enabled)
                        }

                        Button {
                            UIPasteboard.general.string = rid
                            didCopyCode = true
                        } label: {
                            Label(
                                didCopyCode ? "Đã sao chép" : "Sao chép mã phòng",
                                systemImage: didCopyCode ? "checkmark" : "document.on.document"
                            )
                        }
                        .onChange(of: rid) { didCopyCode = false }

                        ShareLink(
                            item: "Mời bạn vào chơi Cờ Tướng PvP! Mã phòng: \(rid)",
                            subject: Text("Mời chơi Cờ Tướng PvP")
                        ) {
                            Label("Chia sẻ mã phòng", systemImage: "square.and.arrow.up")
                        }

                        HStack {
                            Text("Phe của bạn")
                            Spacer()
                            Text(vm.playerSide.displayName)
                                .foregroundStyle(vm.playerSide == .red ? .red : .secondary)
                        }

                        seatRow(label: "Phe Đỏ", side: .red)
                        seatRow(label: "Phe Đen", side: .black)

                        HStack {
                            Text("Tổng thời gian")
                            Spacer()
                            Text(formatGameTime(vm.pvpRoom?.gameTimeSec ?? (Int(gameTimeSec) ?? 0)))
                                .foregroundStyle(.secondary)
                        }

                        HStack {
                            Text("Thời gian mỗi nước")
                            Spacer()
                            Text(formatMoveTimeout(vm.pvpRoom?.moveTimeoutSec ?? (Int(moveTimeoutSec) ?? 0)))
                                .foregroundStyle(.secondary)
                        }

                        Button("Rời phòng", role: .destructive) {
                            actionToConfirm = .leave
                        }
                    }
                } else {
                    Section("Thông tin người chơi") {
                        TextField("Tên hiển thị", text: $bindableVM.pvpDisplayName)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .onChange(of: bindableVM.pvpDisplayName) { _, newValue in
                                if newValue.count > 20 {
                                    bindableVM.pvpDisplayName = String(newValue.prefix(20))
                                }
                            }
                    }

                    Section("Tạo phòng mới") {
                        Picker("Phe của bạn", selection: $hostSide) {
                            ForEach(SidePreference.allCases) { p in
                                Text(p.title).tag(p)
                            }
                        }

                        Picker(selection: $gameTimeSec) {
                            Text("3 phút").tag("180")
                            Text("5 phút").tag("300")
                            Text("10 phút").tag("600")
                            Text("15 phút").tag("900")
                            Text("30 phút").tag("1800")
                            Text("Không giới hạn").tag("0")
                        } label: {
                            Text("Tổng thời gian")
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }

                        Picker(selection: $moveTimeoutSec) {
                            Text("15 giây").tag("15")
                            Text("30 giây").tag("30")
                            Text("60 giây").tag("60")
                            Text("90 giây").tag("90")
                            Text("Không giới hạn").tag("0")
                        } label: {
                            Text("Thời gian mỗi nước")
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }

                        Button {
                            request(.create)
                        } label: {
                            Label("Tạo phòng trực tuyến", systemImage: "plus.circle.fill")
                        }
                        .disabled(pendingAction != nil)
                    }

                    Section("Tham gia phòng") {
                        TextField("Nhập mã phòng", text: $joinCode)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()

                        Button {
                            request(.join)
                        } label: {
                            Label("Vào phòng", systemImage: "arrow.right.circle.fill")
                        }
                        .disabled(pendingAction != nil || joinCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                if pendingAction != nil {
                    Section {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Đang kết nối máy chủ PvP...")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if let err = vm.pvpError {
                    Section {
                        Text(err)
                            .foregroundStyle(.red)
                            .font(.caption)
                    }
                }
            }
            .scrollDismissesKeyboard(.never)
            .alert(
                actionToConfirm == .leave ? "Rời phòng PvP?" : "Thay thế ván đang chơi?",
                isPresented: Binding(
                    get: { actionToConfirm != nil },
                    set: { if !$0 { actionToConfirm = nil } }
                ),
                presenting: actionToConfirm
            ) { action in
                Button(action == .leave ? "Rời phòng" : "Tiếp tục", role: .destructive) {
                    perform(action)
                }
                Button("Hủy", role: .cancel) {}
            } message: { action in
                Text(action == .leave
                    ? "Bạn sẽ rời phòng PvP hiện tại và quay về màn hình chính."
                    : "Vào phòng PvP sẽ thay thế ván hiện tại.")
            }
            .navigationTitle("Phòng trực tuyến")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Đóng")
                    .disabled(pendingAction != nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationContentInteraction(.scrolls)
        .interactiveDismissDisabled(pendingAction != nil)
        .onChange(of: vm.pvpRoom?.status) { oldValue, newValue in
            if oldValue == "waiting" && (newValue == "countdown" || newValue == "playing") {
                dismiss()
            }
        }
    }

    @ViewBuilder
    private func seatRow(label: String, side: Side) -> some View {
        let isMine = vm.playerSide == side
        let isJoined = isMine || (vm.pvpRoom?.playersJoined ?? 1) >= 2 || vm.pvpRoom?.status == "countdown" || vm.pvpRoom?.status == "playing"
        HStack {
            Text(label)
            Spacer()
            Text(isJoined ? vm.pvpPlayerLabel(for: side) : "Đang chờ...")
                .foregroundStyle(isJoined ? .primary : .secondary)
                .lineLimit(1)
        }
    }

    private func formatGameTime(_ seconds: Int) -> String {
        if seconds <= 0 { return "Không giới hạn" }
        return "\(seconds / 60) phút"
    }

    private func formatMoveTimeout(_ seconds: Int) -> String {
        if seconds <= 0 { return "Không giới hạn" }
        return "\(seconds) giây"
    }

    private func request(_ action: RoomAction) {
        if isReplacingGame && !vm.gameOver {
            actionToConfirm = action
        } else {
            perform(action)
        }
    }

    private func perform(_ action: RoomAction) {
        pendingAction = action
        Task {
            defer { pendingAction = nil }
            switch action {
            case .create:
                await vm.createPvpRoom(hostSide: hostSide, gameTimeSec: gameTimeSec, moveTimeoutSec: moveTimeoutSec)
                if vm.pvpRoomId != nil {
                    onEnterRoom()
                    dismiss()
                }
            case .join:
                if await vm.joinPvpRoom(roomId: joinCode) {
                    onEnterRoom()
                    dismiss()
                }
            case .leave:
                vm.leavePvpRoom()
                onLeaveRoom()
                dismiss()
            }
        }
    }
}
