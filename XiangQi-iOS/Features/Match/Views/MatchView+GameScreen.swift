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
                                statusBar
                                replayControls
                            }
                        }
                        .frame(width: min(350, size.width * 0.45))
                    }
                } else if dynamicTypeSize.isAccessibilitySize || size.height < 420 {
                    ScrollView {
                        VStack(spacing: 10) {
                            statusBar
                            boardArea.frame(height: min(size.width * 1.12, 580))
                                .padding(.horizontal, -6.5)
                                .offset(y: 18)
                            replayControls
                        }
                    }
                } else {
                    VStack(spacing: 8) {
                        statusBar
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

    var statusBar: some View {
        MatchStatusBarView(accent: accent, onOpenLobby: { sheet = .lobby }) {
            rematchStatus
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
            countdownNumber: vm.pvpCountdownRemainingSec,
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

}
