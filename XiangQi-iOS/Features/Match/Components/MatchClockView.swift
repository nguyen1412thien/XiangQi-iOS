import SwiftUI

struct MatchClockView: View {
    let vm: GameViewModel
    let accent: Color

    var body: some View {
        HStack(spacing: 8) {
            clockCard(side: .red, ms: vm.pvpRedTimeMs, active: !vm.gameOver && vm.turn == .red)
            clockCard(side: .black, ms: vm.pvpBlackTimeMs, active: !vm.gameOver && vm.turn == .black)
            moveTimerBadge
        }
        .font(.caption.monospacedDigit().weight(.semibold))
    }

    private func clockCard(side: Side, ms: Int, active: Bool) -> some View {
        let isUnlimited = (vm.pvpRoom?.gameTimeSec ?? 0) == 0
        return HStack(spacing: 6) {
            Circle()
                .fill(side == .red ? Color.red : Color(white: 0.22))
                .overlay(Circle().stroke(.primary.opacity(0.35), lineWidth: 0.8))
                .frame(width: 8, height: 8)

            Text(vm.pvpPlayerLabel(for: side))
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 4)

            Text(isUnlimited ? "∞" : formatMs(ms))
                .monospacedDigit()
                .fontWeight(.bold)
        }
        .foregroundStyle(active ? .primary : .secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(
            active ? accent.opacity(0.18) : .primary.opacity(0.05),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay {
            if active {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(accent.opacity(0.45), lineWidth: 1)
            }
        }
    }

    @ViewBuilder
    private var moveTimerBadge: some View {
        if let remaining = vm.pvpMoveTimeLeftMs,
           !vm.gameOver,
           (vm.pvpRoom?.moveTimeoutSec ?? 0) > 0 {
            let sec = max(0, remaining / 1000)
            HStack(spacing: 3) {
                Image(systemName: "timer")
                Text("\(sec)s")
            }
            .foregroundStyle(sec <= 10 ? .red : .secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                (sec <= 10 ? Color.red : Color.secondary).opacity(0.14),
                in: Capsule()
            )
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private func formatMs(_ ms: Int) -> String {
        let totalSec = max(0, ms / 1000)
        return String(format: "%02d:%02d", totalSec / 60, totalSec % 60)
    }
}
