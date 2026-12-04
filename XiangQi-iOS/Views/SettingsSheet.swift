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

                Section("Âm thanh & Trợ lý") {
                    Toggle(isOn: $vm.isSoundEnabled) {
                        Label(
                            "Âm thanh",
                            systemImage: vm.isSoundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill"
                        )
                    }

                    Toggle(isOn: $vm.isHapticsEnabled) {
                        Label("Rung", systemImage: "iphone.radiowaves.left.and.right")
                    }

                    SecureField("Gemini API Key (tùy chọn)", text: $vm.geminiApiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("Ghi công âm thanh") {
                    Text("Giọng chiếu tướng “将军” © 2009 Yue Tan, The Shtooka Project. Bản thu được chuyển từ Ogg sang WAV.")
                    Link("Bản thu gốc", destination: URL(string: "https://commons.wikimedia.org/wiki/File:Zh-jiangjun.ogg")!)
                    Link("Giấy phép CC BY-SA 3.0 US", destination: URL(string: "https://creativecommons.org/licenses/by-sa/3.0/us/")!)
                }
            }
            .scrollDismissesKeyboard(.never)
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationContentInteraction(.scrolls)
    }
}
