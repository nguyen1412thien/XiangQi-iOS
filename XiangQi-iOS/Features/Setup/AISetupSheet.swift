import SwiftUI

struct AISetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State var level: Int
    @State var side: SidePreference
    let onStart: (Int, SidePreference) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Picker("Độ khó", selection: $level) {
                    ForEach(1...10, id: \.self) { level in
                        Text(AILevelInfo.title(for: level)).tag(level)
                    }
                }
                Picker("Phe của bạn", selection: $side) {
                    ForEach(SidePreference.allCases) { side in
                        Text(side.title).tag(side)
                    }
                }
                Button("Bắt đầu") { onStart(level, side) }
                    .frame(maxWidth: .infinity)
                    .fontWeight(.semibold)
            }
            .contentMargins(.top, 0, for: .scrollContent)
            .navigationTitle("Chơi với máy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Label("Đóng", systemImage: "xmark")
                            .labelStyle(.iconOnly)
                    }
                }
            }
        }
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(245), .large])
    }
}
