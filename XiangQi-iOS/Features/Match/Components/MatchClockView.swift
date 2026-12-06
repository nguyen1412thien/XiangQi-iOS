import SwiftUI

struct MatchClockView: View {
    let vm: GameViewModel

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                clockBadges
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    clockBadge(side: .red, ms: vm.pvpRedTimeMs, active: !vm.gameOver && vm.turn == .red)
                    clockBadge(side: .black, ms: vm.pvpBlackTimeMs, active: !vm.gameOver && vm.turn == .black)
                }
                moveTimerBadge
            }
        }
        .font(.caption.monospacedDigit().weight(.semibold))
    }

    @ViewBuilder
    private var clockBadges: some View {
        clockBadge(side: .red, ms: vm.pvpRedTimeMs, active: !vm.gameOver && vm.turn == .red)
        clockBadge(side: .black, ms: vm.pvpBlackTimeMs, active: !vm.gameOver && vm.turn == .black)
        moveTimerBadge
    }

    private func clockBadge(side: Side, ms: Int, active: Bool) -> some View {
        let isUnlimited = (vm.pvpRoom?.gameTimeSec ?? 0) == 0
        return HStack(spacing: 5) {
            Circle()
                .fill(side == .red ? Color.red : Color(white: 0.22))
                .overlay(Circle().stroke(.primary.opacity(0.35), lineWidth: 0.8))
                .frame(width: 8, height: 8)
            Text(vm.pvpPlayerLabel(for: side))
                .lineLimit(1)
            Text("· \(isUnlimited ? "∞" : formatMs(ms))")
        }
        .foregroundStyle(active ? .primary : .secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(active ? Color.accentColor.opacity(0.14) : Color.clear, in: Capsule())
    }

    @ViewBuilder
    private var moveTimerBadge: some View {
        if let remaining = vm.pvpMoveTimeLeftMs, !vm.gameOver {
            let sec = max(0, remaining / 1000)
            HStack(spacing: 3) {
                Image(systemName: "timer")
                Text("\(sec)s")
            }
            .foregroundStyle(sec <= 10 ? .red : .secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background((sec <= 10 ? Color.red : Color.secondary).opacity(0.14), in: Capsule())
        }
    }

    private func formatMs(_ ms: Int) -> String {
        let totalSec = max(0, ms / 1000)
        return String(format: "%02d:%02d", totalSec / 60, totalSec % 60)
    }
}
