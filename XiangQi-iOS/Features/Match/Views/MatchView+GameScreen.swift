import SwiftUI

extension MatchView {
    var gameScreen: some View {
        GeometryReader { geometry in
            let size = geometry.size
            Group {
                if size.width >= 650 && size.height < 550 {
                    HStack(spacing: 14) {
                        boardArea
                        ScrollView {
                            VStack(spacing: 12) {
                                statusGlassPill
                                aiStats
                                replayControls
                            }
                        }
                        .frame(width: min(350, size.width * 0.45))
                    }
                } else if dynamicTypeSize.isAccessibilitySize || size.height < 420 {
                    ScrollView {
                        VStack(spacing: 10) {
                            statusGlassPill
                            aiStats
                            boardArea.frame(height: min(size.width * 1.12, 580))
                                .padding(.horizontal, -6.5)
                                .offset(y: 18)
                            replayControls
                        }
                    }
                } else {
                    VStack(spacing: 8) {
                        statusGlassPill
                        aiStats
                        boardArea
                            .padding(.horizontal, -6.5)
                            .offset(y: 18)
                        replayControls
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: 1100, maxHeight: .infinity)
            .frame(maxWidth: .infinity)
        }
        .background {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { vm.clearSelection() }
        }
    }

    @ViewBuilder
    var aiStats: some View {
        if vm.mode == .ai && vm.winStreak >= 2 {
            Label("\(vm.winStreak)", systemImage: "bolt.fill")
                .accessibilityLabel("Chuỗi \(vm.winStreak) trận thắng")
                .font(.caption.monospacedDigit().weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
                .onTapGesture { vm.clearSelection() }
        }
    }

    var boardArea: some View {
        boardView.overlay {
            if vm.gameOver && vm.replayIndex == nil {
                gameOverOverlay
                    .padding(8)
            }
        }
    }

    var boardView: some View {
        SpriteKitBoardView(
            board: vm.displayedBoard,
            theme: vm.visualTheme,
            pieceStyle: vm.pieceStyle,
            isFlipped: vm.isBoardFlipped,
            selected: vm.replayIndex == nil ? vm.selectedSquare : nil,
            legalMoves: vm.replayIndex == nil ? vm.legalMovesForSelected : [],
            lastMove: vm.displayedLastMove,
            coachMove: vm.replayIndex == nil ? vm.coachHighlightMove : nil,
            inCheckSide: vm.replayIndex == nil ? vm.inCheckSide : nil,
            moveAudioID: vm.moveAudioID,
            moveIsCheck: vm.moveIsCheck,
            openingAnimationID: vm.openingAnimationID,
            undoMoves: vm.undoMoves,
            undoMoveAudioID: vm.undoMoveAudioID,
            onMoveContact: { vm.playMoveAudio(id: $0) },
            onUndoMoveContact: { vm.playUndoMoveAudio(id: $0) },
            onSquareTapped: { vm.handleSquareTap(r: $0, c: $1) },
            canInteract: vm.canHumanInteract(),
            activeTurn: vm.turn,
            onPieceDragged: { vm.handlePieceDrag(from: $0, to: $1) },
            onDeselect: { vm.clearSelection() }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    var replayControls: some View {
        let isVisible = vm.replayIndex != nil
        return ReplayControls()
            .opacity(isVisible ? 1 : 0)
            .allowsHitTesting(isVisible)
            .accessibilityHidden(!isVisible)
    }

    // MARK: - Status Pill
    var statusGlassPill: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Circle()
                    .fill(vm.turn == .red ? Color.red : Color(white: 0.25))
                    .overlay(Circle().stroke(.white.opacity(0.6), lineWidth: 1))
                    .frame(width: 11, height: 11)

                ZStack(alignment: .leading) {
                    Text(vm.statusText)
                        .opacity(vm.replayIndex == nil ? 1 : 0)
                        .accessibilityHidden(vm.replayIndex != nil)
                    Text("Đang xem lại nước \(vm.replayIndex ?? vm.history.count)/\(vm.history.count)")
                        .opacity(vm.replayIndex == nil ? 0 : 1)
                        .accessibilityHidden(vm.replayIndex == nil)
                }
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)

                if vm.mode == .ai {
                    ProgressView()
                        .controlSize(.mini)
                        .opacity(vm.isAIThinking ? 1 : 0)
                        .accessibilityHidden(!vm.isAIThinking)
                }
            }

            // Keep the board geometry stable when the opening name first appears.
            Text(vm.openingName)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .opacity(vm.history.isEmpty ? 0 : 1)
                .accessibilityHidden(vm.history.isEmpty)

            if vm.mode == .pvp, let error = vm.pvpMoveError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            if vm.mode == .pvp, vm.gameOver, vm.replayIndex != nil {
                rematchStatus
            }

            if vm.mode == .pvp, vm.pvpRoom != nil {
                MatchClockView(vm: vm)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground).opacity(colorScheme == .dark ? 0.78 : 0.86),
            in: .rect(cornerRadius: 16)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(accent.opacity(0.18), lineWidth: 1)
        }
        .contentShape(.rect(cornerRadius: 16))
        .onTapGesture {
            if vm.mode == .pvp, vm.pvpRoom?.status == "waiting" {
                sheet = .lobby
            } else {
                vm.clearSelection()
            }
        }
    }
}
