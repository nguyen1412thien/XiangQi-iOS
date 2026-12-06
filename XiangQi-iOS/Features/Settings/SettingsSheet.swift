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

                    Picker(selection: $vm.checkVoice) {
                        ForEach(CheckVoice.allCases) { voice in
                            Text(voice.title).tag(voice)
                        }
                    } label: {
                        Label("Giọng chiếu", systemImage: "waveform")
                    }

                    SecureField("Gemini API Key (tùy chọn)", text: $vm.geminiApiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section {
                    NavigationLink {
                        AudioCreditsView()
                    } label: {
                        Label("Bản quyền", systemImage: "doc.text")
                    }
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

private struct AudioCreditsView: View {
    var body: some View {
        List {
            Section("Âm thanh chiếu tướng") {
                Text("Có thể chọn giữa hai âm do người dùng cung cấp từ tài nguyên game Tencent QQ; các bản MP3 đã chuyển sang WAV PCM mono 44,1 kHz.")
            }

            Section(VisualTheme.pixel.title) {
                Text("“Doom Bell” của Ev-Dawg. Đã cắt còn 1,55 giây đầu và xử lý âm thanh.")
                Link("Nguồn: Doom Bell", destination: URL(string: "https://freesound.org/people/Ev-Dawg/sounds/335991/")!)
                Link("Giấy phép CC BY-NC 3.0", destination: URL(string: "https://creativecommons.org/licenses/by-nc/3.0/")!)

                Text("“Clicking Large Stones Together 1” của F.M.Audio. Đã cắt còn 0,071 giây và xử lý âm thanh.")
                Link("Nguồn: Clicking Large Stones Together 1", destination: URL(string: "https://freesound.org/people/F.M.Audio/sounds/570526/")!)
                Link("Giấy phép CC BY 4.0", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)

                Text("“Perfect Gong” của qubodup, dựa trên hai bản thu của Benboncan. Đã cắt và xử lý âm thanh.")
                Link("Nguồn: Perfect Gong", destination: URL(string: "https://freesound.org/people/qubodup/sounds/160513/")!)
                Link("Bản thu gốc: Benboncan 62588", destination: URL(string: "https://freesound.org/people/Benboncan/sounds/62588/")!)
                Link("Bản thu gốc: Benboncan 62587", destination: URL(string: "https://freesound.org/people/Benboncan/sounds/62587/")!)
                Link("Giấy phép CC BY 4.0", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)

                Text("“Patting stone wall” của vestibule-door (CC0).")
                Link("Nguồn: Patting stone wall", destination: URL(string: "https://freesound.org/people/vestibule-door/sounds/669723/")!)

                Text("“Stone Hit” của CamoMano (CC0).")
                Link("Nguồn: Stone Hit", destination: URL(string: "https://freesound.org/people/CamoMano/sounds/431019/")!)

                Text("“Vibraphone Sting” của nomiqbomi (CC0).")
                Link("Nguồn: Vibraphone Sting", destination: URL(string: "https://freesound.org/people/nomiqbomi/sounds/578406/")!)
            }
        }
        .navigationTitle("Bản quyền")
        .navigationBarTitleDisplayMode(.inline)
    }
}
