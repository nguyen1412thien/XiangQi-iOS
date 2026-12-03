import SwiftUI

struct SettingsSheet: View {
    @Environment(GameViewModel.self) private var vm
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var vm = vm
        NavigationStack {
            Form {
                Section("Đồ họa & Quân cờ") {
                    Picker("Chủ đề", selection: $vm.visualTheme) {
                        ForEach(VisualTheme.allCases) { theme in
                            Text(theme.title).tag(theme)
                        }
                    }

                    Picker("Chữ quân cờ", selection: $vm.pieceStyle) {
                        ForEach(PieceStyle.allCases) { style in
                            Text(style.title).tag(style)
                        }
                    }
                }

                Section("Đánh với máy (AI)") {
                    Picker("Cấp độ AI", selection: $vm.aiLevel) {
                        ForEach(1...10, id: \.self) { lvl in
                            Text(AILevelInfo.title(for: lvl)).tag(lvl)
                        }
                    }

                    Picker("Phe của bạn", selection: $vm.sidePreference) {
                        ForEach(SidePreference.allCases) { pref in
                            Text(pref.title).tag(pref)
                        }
                    }
                }

                Section("Âm thanh & Trợ lý") {
                    Toggle("Âm thanh & Rung", isOn: $vm.isSoundEnabled)

                    SecureField("Gemini API Key (tùy chọn)", text: $vm.geminiApiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
