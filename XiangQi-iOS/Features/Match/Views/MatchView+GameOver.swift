import SwiftUI

extension MatchView {
    // MARK: - Game Over Overlay
    var gameOverOverlay: some View {
        VStack(spacing: 12) {
            Image(systemName: vm.winner == vm.playerSide ? "crown.fill" : "flag.checkered")
                .font(.system(size: 36))
                .foregroundStyle(vm.winner == vm.playerSide ? .yellow : .orange)

            Text(vm.winner.map { "\($0.displayName) Thắng!" } ?? "Hòa Cờ")
                .font(.title2.bold())

            Text(vm.gameOverReason)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            let showChoices = showsRematchChoices
            if !showChoices {
                HStack(spacing: 8) { gameOverActions }
            }

            if showChoices {
                HStack(spacing: 8) {
                    swapSidesButton

                    Button { playAgain(swapSides: false) } label: {
                        gameOverButtonLabel("Đánh lại", fillsWidth: true)
                    }
                    .buttonStyle(.glassProminent)
                }
            }
        }
        .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? 320 : 224)
        .multilineTextAlignment(.center)
        .padding(20)
        .xiangqiGlass(RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.4), radius: 20)
    }

    var swapSidesButton: some View {
        Button { playAgain(swapSides: true) } label: {
            gameOverButtonLabel("Đổi phe", fillsWidth: true)
        }
        .buttonStyle(.glass)
    }

    @ViewBuilder
    var gameOverActions: some View {
        Button {
            vm.jumpToReplay(vm.history.count)
        } label: {
            gameOverButtonLabel("Xem lại", fillsWidth: true)
        }
        .buttonStyle(.glass)
        .disabled(vm.history.isEmpty)
        .accessibilityHint(vm.history.isEmpty ? Text("Ván này chưa có nước đi") : Text(""))

        Button(action: requestNewGame) {
            gameOverButtonLabel("Ván mới", fillsWidth: true)
        }
        .buttonStyle(.glassProminent)
    }

    func gameOverButtonLabel(_ title: LocalizedStringKey, fillsWidth: Bool = false) -> some View {
        Text(title)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minWidth: fillsWidth ? 0 : 74, maxWidth: fillsWidth ? .infinity : nil, minHeight: 32)
    }
}
