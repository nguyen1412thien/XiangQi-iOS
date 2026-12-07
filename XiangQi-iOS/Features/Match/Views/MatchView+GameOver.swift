import SwiftUI

extension MatchView {
    // MARK: - Game Over Overlay
    var gameOverOverlay: some View {
        VStack(spacing: 12) {
            if vm.visualTheme == .woodGrain, let winner = vm.winner {
                WoodGrainResultMark(won: winner == vm.playerSide)
            } else {
                Image(systemName: vm.winner == vm.playerSide ? "crown.fill" : "flag.checkered")
                    .font(.system(size: 36))
                    .foregroundStyle(vm.winner == vm.playerSide ? .yellow : .orange)
            }

            Text(vm.winner.map { "\($0.displayName) Thắng!" } ?? "Hòa Cờ")
                .font(.title2.bold())

            Text(vm.gameOverReason)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            let showChoices = showsRematchChoices && (vm.mode != .pvp || vm.canOfferRematch)
            if !showChoices {
                HStack(spacing: 8) { gameOverActions }
            }

            if vm.mode == .pvp {
                rematchStatus
            }

            if showChoices {
                HStack(spacing: 8) {
                    swapSidesButton

                    Button { playAgain(swapSides: false) } label: {
                        gameOverButtonLabel("Đánh lại", fillsWidth: true)
                    }
                    .buttonStyle(.glassProminent)
                }
                .disabled(vm.isSendingRematch)
            } else if vm.mode == .pvp && vm.pvpRoom?.supportsRematch == false {
                Text("Máy chủ chưa hỗ trợ đánh lại trong phòng.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
        .disabled(vm.mode == .pvp && (!vm.canOfferRematch || vm.isSendingRematch))
    }

    func gameOverButtonLabel(_ title: LocalizedStringKey, fillsWidth: Bool = false) -> some View {
        Text(title)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minWidth: fillsWidth ? 0 : 74, maxWidth: fillsWidth ? .infinity : nil, minHeight: 32)
    }

    @ViewBuilder
    var rematchStatus: some View {
        if let offer = vm.visibleRematchOffer {
            VStack(spacing: 8) {
                if vm.sentRematchOffer(offer) {
                    Text(offer.swapSides ? "Đang chờ đối thủ đồng ý đổi phe…" : "Đang chờ đối thủ đồng ý đánh lại…")
                        .font(.subheadline)
                    Button { vm.cancelRematch(offer) } label: {
                        gameOverButtonLabel("Hủy lời mời")
                    }
                    .buttonStyle(.bordered)
                } else {
                    Text(offer.swapSides ? "Đối thủ mời đánh lại và đổi phe." : "Đối thủ mời đánh lại, giữ nguyên phe.")
                        .font(.subheadline)
                    ViewThatFits(in: .horizontal) {
                        if !dynamicTypeSize.isAccessibilitySize {
                            HStack(spacing: 8) { rematchResponseButtons(for: offer) }
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        VStack(spacing: 8) { rematchResponseButtons(for: offer) }
                    }
                }
            }
            .disabled(vm.isSendingRematch)
        }

        if vm.isSendingRematch {
            ProgressView()
                .controlSize(.small)
                .accessibilityLabel("Đang gửi yêu cầu đánh lại")
        }

        if let error = vm.pvpRematchError {
            Text(error)
                .font(.caption)
                .foregroundStyle(.red)
        } else if let notice = vm.pvpRematchNotice {
            Text(notice)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    func rematchResponseButtons(for offer: PvPRematchOffer) -> some View {
        Button { vm.respondToRematch(offer, accept: false) } label: {
            gameOverButtonLabel("Từ chối")
        }
        .buttonStyle(.bordered)

        Button { vm.respondToRematch(offer, accept: true) } label: {
            gameOverButtonLabel("Đồng ý")
        }
        .buttonStyle(.glassProminent)
    }
}
