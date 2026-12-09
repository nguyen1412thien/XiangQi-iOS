import SwiftUI
import UIKit

struct SavedGamesSheet: View {
    enum Tab: String, CaseIterable, Identifiable {
        case saved = "Đã lưu"
        case history = "Lịch sử"
        var id: Self { self }
    }

    @Environment(GameViewModel.self) private var vm
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var canSaveCurrent: Bool = true
    var onOpenGame: (() -> Void)? = nil

    @State private var selectedTab: Tab = .saved
    @State private var saveToLoad: SavedGameSummary?
    @State private var saveToRename: SavedGameSummary?
    @State private var renameText = ""
    @State private var saveName = ""
    @State private var showingFENImport = false
    @State private var fenInput = ""
    @State private var fenError: String?
    @FocusState private var isNameFocused: Bool

    private var accent: Color {
        vm.visualTheme.accentColor(for: colorScheme)
    }

    private var filteredGames: [SavedGameSummary] {
        switch selectedTab {
        case .saved:
            return vm.savedGames.filter { !$0.isFinished }
        case .history:
            return vm.savedGames.filter { $0.isFinished }
        }
    }

    private var canOverwriteCurrent: Bool {
        guard canSaveCurrent, !vm.gameOver, let id = vm.currentSaveID else { return false }
        return vm.savedGames.contains { $0.id == id && !$0.isFinished }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Danh mục", selection: $selectedTab) {
                    ForEach(Tab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                if canSaveCurrent && selectedTab == .saved {
                    HStack(spacing: 8) {
                        TextField("Tên ván cờ (tùy chọn)", text: $saveName)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .glassEffect(.regular, in: .capsule)
                            .focused($isNameFocused)
                            .submitLabel(.done)
                            .onSubmit { save(overwrite: false) }

                        if canOverwriteCurrent {
                            Button("Cập nhật") {
                                save(overwrite: true)
                            }
                            .buttonStyle(.glass)
                        }

                        Button("Lưu") {
                            save(overwrite: false)
                        }
                        .buttonStyle(.glassProminent)
                    }
                    .padding(.horizontal)
                }

                if filteredGames.isEmpty {
                    ContentUnavailableView(
                        selectedTab == .saved ? "Chưa có ván đã lưu" : "Chưa có lịch sử đấu",
                        systemImage: selectedTab == .saved ? "tray" : "clock.arrow.circlepath",
                        description: Text(
                            selectedTab == .saved
                                ? "Lưu lại ván cờ hiện tại hoặc nhập thế cờ FEN để chơi sau."
                                : "Các ván đấu đã kết thúc sẽ tự động xuất hiện tại đây."
                        )
                    )
                } else {
                    List {
                        ForEach(filteredGames) { save in
                            Button {
                                if !canSaveCurrent || vm.gameOver {
                                    load(save)
                                } else {
                                    saveToLoad = save
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    MiniBoardView(fen: save.lastFEN, accent: accent)

                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Text(save.name)
                                                .font(.headline)
                                                .lineLimit(1)
                                            if save.id == vm.currentSaveID && !save.isFinished {
                                                Text("Đang mở")
                                                    .font(.caption2.weight(.semibold))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(accent.opacity(0.16), in: .capsule)
                                                    .foregroundStyle(accent)
                                            }
                                        }

                                        Text("\(save.mode.title) · \(save.moveCount) nước · \(save.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)

                                        if save.isFinished && !save.gameOverReason.isEmpty {
                                            Text(save.gameOverReason)
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(accent)
                                        }
                                    }

                                    Spacer(minLength: 4)

                                    Image(systemName: "play.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(accent)
                                }
                                .padding(.vertical, 2)
                            }
                            .tint(.primary)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    vm.deleteSave(save)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                Button {
                                    renameText = save.name
                                    saveToRename = save
                                } label: {
                                    Image(systemName: "pencil")
                                }
                                .tint(.orange)
                            }
                            .contextMenu {
                                Button {
                                    if !canSaveCurrent || vm.gameOver {
                                        load(save)
                                    } else {
                                        saveToLoad = save
                                    }
                                } label: {
                                    Label("Mở ván", systemImage: "play.fill")
                                }

                                Button {
                                    renameText = save.name
                                    saveToRename = save
                                } label: {
                                    Label("Đổi tên", systemImage: "pencil")
                                }

                                Button {
                                    UIPasteboard.general.string = save.lastFEN
                                } label: {
                                    Label("Sao chép FEN", systemImage: "doc.on.doc")
                                }

                                Button {
                                    UIPasteboard.general.string = vm.exportMovesText(for: save)
                                } label: {
                                    Label("Sao chép biên bản", systemImage: "list.number")
                                }

                                Divider()

                                Button(role: .destructive) {
                                    vm.deleteSave(save)
                                } label: {
                                    Label("Xóa", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollDismissesKeyboard(.never)
                }
            }
            .alert("Mở ván đã lưu?", isPresented: Binding(
                get: { saveToLoad != nil },
                set: { if !$0 { saveToLoad = nil } }
            ), presenting: saveToLoad) { save in
                Button("Mở ván", role: .destructive) { load(save) }
                Button("Tiếp tục chơi", role: .cancel) {}
            } message: { _ in
                Text("Ván đã lưu sẽ thay thế ván đang chơi.")
            }
            .alert("Đổi tên ván cờ", isPresented: Binding(
                get: { saveToRename != nil },
                set: { if !$0 { saveToRename = nil } }
            ), presenting: saveToRename) { save in
                TextField("Tên mới", text: $renameText)
                Button("Lưu") {
                    vm.renameSave(save, newName: renameText)
                    saveToRename = nil
                }
                Button("Hủy", role: .cancel) { saveToRename = nil }
            }
            .alert("Nhập thế cờ FEN", isPresented: $showingFENImport) {
                TextField("Dán chuỗi FEN...", text: $fenInput)
                Button("Mở thế cờ") {
                    if vm.loadFromFEN(fenInput, mode: .local) {
                        fenInput = ""
                        fenError = nil
                        onOpenGame?()
                        dismiss()
                    } else {
                        fenError = "Chuỗi FEN không hợp lệ. Vui lòng kiểm tra lại."
                    }
                }
                Button("Hủy", role: .cancel) { fenInput = "" }
            } message: {
                Text("Nhập chuỗi FEN chuẩn Cờ Tướng (10 hàng, 9 cột) để xếp bàn cờ ngay.")
            }
            .alert("Lỗi FEN", isPresented: Binding(
                get: { fenError != nil },
                set: { if !$0 { fenError = nil } }
            )) {
                Button("Đóng", role: .cancel) {}
            } message: {
                Text(fenError ?? "")
            }
            .padding(.top, 8)
            .navigationTitle("Ván cờ & Lịch sử")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        if let paste = UIPasteboard.general.string, paste.contains("/") {
                            fenInput = paste
                        }
                        showingFENImport = true
                    } label: {
                        Label("Nhập FEN", systemImage: "square.and.arrow.down")
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationContentInteraction(.scrolls)
    }

    private func load(_ game: SavedGameSummary) {
        vm.loadGame(game)
        onOpenGame?()
        dismiss()
    }

    private func save(overwrite: Bool) {
        vm.saveCurrentGame(name: saveName, overwriteExisting: overwrite)
        saveName = ""
        isNameFocused = false
    }
}
