import SwiftUI
import CoreImage.CIFilterBuiltins

struct PvPLobbySheet: View {
    @Environment(GameViewModel.self) private var vm
    @Environment(\.dismiss) private var dismiss

    let isReplacingGame: Bool
    let onEnterRoom: () -> Void

    @State private var actionToConfirm: RoomAction?
    @State private var hostSide: SidePreference = .random
    @State private var gameTimeSec = "600"
    @State private var moveTimeoutSec = "60"
    @State private var joinCode = ""
    @State private var pendingAction: RoomAction?
    @State private var didCopyCode = false

    private enum RoomAction { case create, join, leave }

    private static let qrContext = CIContext()

    var body: some View {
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
                        HStack {
                            Text("Phe của bạn")
                            Spacer()
                            Text(vm.playerSide.displayName)
                                .foregroundStyle(vm.playerSide == .red ? .red : .primary)
                        }
                        if let qrImg = generateQRCode(from: "https://chinesechess-yqxn.onrender.com/?room=\(rid)") {
                            HStack {
                                Spacer()
                                Image(uiImage: qrImg)
                                    .interpolation(.none)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 160, height: 160)
                                    .padding(8)
                                    .background(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .accessibilityLabel("Mã QR mời vào phòng")
                                Spacer()
                            }
                        }
                        Button {
                            UIPasteboard.general.string = rid
                            didCopyCode = true
                        } label: {
                            Label(didCopyCode ? "Đã sao chép" : "Sao chép mã phòng",
                                  systemImage: didCopyCode ? "checkmark" : "document.on.document")
                        }
                        .onChange(of: rid) { didCopyCode = false }
                        Button("Rời phòng", role: .destructive) {
                            request(.leave)
                        }
                    }
                } else {
                    Section("Tạo phòng mới") {
                        Picker("Phe của bạn", selection: $hostSide) {
                            ForEach(SidePreference.allCases) { p in
                                Text(p.title).tag(p)
                            }
                        }
                        Picker("Thời gian mỗi bên", selection: $gameTimeSec) {
                            Text("5 phút").tag("300")
                            Text("10 phút").tag("600")
                            Text("15 phút").tag("900")
                            Text("Không giới hạn").tag("0")
                        }
                        Picker("Giới hạn mỗi nước", selection: $moveTimeoutSec) {
                            Text("30 giây").tag("30")
                            Text("60 giây").tag("60")
                            Text("Không giới hạn").tag("0")
                        }

                        Button {
                            request(.create)
                        } label: {
                            HStack {
                                Text("Tạo phòng & Lấy mã mời")
                                if pendingAction == .create { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(pendingAction != nil)
                    }

                    Section("Vào phòng đã có") {
                        TextField("Nhập mã phòng (vd: A1B2C3)...", text: $joinCode)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()

                        Button {
                            request(.join)
                        } label: {
                            HStack {
                                Text("Vào phòng")
                                if pendingAction == .join {
                                    Spacer()
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(pendingAction != nil || joinCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                if let err = vm.pvpError {
                    Section {
                        Text(err)
                            .foregroundStyle(.red)
                    }
                }
            }
            .scrollDismissesKeyboard(.never)
            .alert(actionToConfirm == .leave ? "Rời phòng PvP?" : "Thay thế ván đang chơi?", isPresented: Binding(
                get: { actionToConfirm != nil },
                set: { if !$0 { actionToConfirm = nil } }
            ), presenting: actionToConfirm) { action in
                Button(action == .leave ? "Rời phòng" : "Tiếp tục", role: .destructive) { perform(action) }
                Button("Hủy", role: .cancel) {}
            } message: { action in
                Text(action == .leave ? "Bạn sẽ rời ván PvP hiện tại." : "Vào phòng PvP sẽ thay thế ván hiện tại.")
            }
            .navigationTitle("Chơi với bạn bè (PvP)")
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
        .onChange(of: playingRoomID) { _, roomID in
            guard roomID != nil, pendingAction != .join else { return }
            onEnterRoom()
            dismiss()
        }
    }

    private var playingRoomID: String? {
        guard vm.mode == .pvp, let room = vm.pvpRoom, room.status == "playing" else { return nil }
        return room.roomId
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
                if vm.pvpRoomId != nil { onEnterRoom() }
            case .join:
                if await vm.joinPvpRoom(roomId: joinCode) {
                    onEnterRoom()
                    dismiss()
                }
            case .leave:
                vm.leavePvpRoom()
                vm.startNewGame(mode: .ai)
            }
        }
    }

    private func generateQRCode(from string: String) -> UIImage? {
        let qrFilter = CIFilter.qrCodeGenerator()
        qrFilter.message = Data(string.utf8)
        guard let outputImage = qrFilter.outputImage,
              let cgimg = Self.qrContext.createCGImage(outputImage, from: outputImage.extent) else {
            return nil
        }
        return UIImage(cgImage: cgimg)
    }
}
