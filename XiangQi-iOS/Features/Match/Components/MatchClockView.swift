import SwiftUI

struct MatchClockView: View {
    let vm: GameViewModel

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                clockLabels
            }
            VStack(alignment: .leading, spacing: 4) {
                clockLabels
            }
        }
        .font(.caption.monospacedDigit().weight(.semibold))
    }

    @ViewBuilder
    private var clockLabels: some View {
        Text("Đỏ: \(formatMs(vm.pvpRedTimeMs))")
            .foregroundStyle(.red)
            .fixedSize(horizontal: true, vertical: false)
        Text("Đen: \(formatMs(vm.pvpBlackTimeMs))")
            .fixedSize(horizontal: true, vertical: false)
        if let remaining = vm.pvpMoveTimeLeftMs {
            Text("Nước: \(max(0, remaining / 1000))s")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private func formatMs(_ ms: Int) -> String {
        let totalSec = max(0, ms / 1000)
        return String(format: "%02d:%02d", totalSec / 60, totalSec % 60)
    }
}
