import SwiftUI

struct SavedGamesSheet: View {
    @Environment(GameViewModel.self) private var vm
    @Environment(\.dismiss) private var dismiss
    @State private var saveToLoad: SavedGame?
    @State private var saveName = ""
    @FocusState private var isNameFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    TextField("Tên ván cờ (tùy chọn)", text: $saveName)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .glassEffect(.regular, in: .capsule)
                        .focused($isNameFocused)
                        .submitLabel(.done)
                        .onSubmit(save)

                    Button("Lưu", action: save)
                    .buttonStyle(.glassProminent)
                }
                .padding(.horizontal)

                if vm.savedGames.isEmpty {
                    ContentUnavailableView(
                        "Chưa có ván đã lưu",
                        systemImage: "tray",
                        description: Text("Lưu lại ván cờ hiện tại để tiếp tục sau.")
                    )
                } else {
                    List {
                        ForEach(vm.savedGames) { save in
                            Button {
                                if vm.gameOver {
                                    load(save)
                                } else {
                                    saveToLoad = save
                                }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(save.name)
                                            .font(.headline)
                                        Text("\(save.mode.title) · \(save.history.count) nước · \(save.date.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "play.circle.fill")
                                        .foregroundStyle(vm.visualTheme.accentColor)
                                }
                            }
                            .tint(.primary)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button {
                                    vm.deleteSave(save)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .tint(.red)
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
            .padding(.top, 8)
            .navigationTitle("Ván cờ đã lưu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationContentInteraction(.scrolls)
    }

    private func load(_ game: SavedGame) {
        vm.loadGame(game)
        dismiss()
    }

    private func save() {
        vm.saveCurrentGame(name: saveName)
        saveName = ""
        isNameFocused = false
    }
}
