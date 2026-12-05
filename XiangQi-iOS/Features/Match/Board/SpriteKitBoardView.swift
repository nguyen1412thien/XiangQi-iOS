import SwiftUI
import SpriteKit

struct SpriteKitBoardView: UIViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let board: [[Piece?]]
    let theme: VisualTheme
    let pieceStyle: PieceStyle
    let isFlipped: Bool
    let selected: BoardSquare?
    let legalMoves: [Move]
    let lastMove: Move?
    let coachMove: Move?
    let inCheckSide: Side?
    let moveAudioID: UUID?
    let moveIsCheck: Bool
    let openingAnimationID: UUID
    let undoMove: Move?
    let undoMoveAudioID: UUID?
    let onMoveContact: (UUID) -> Void
    let onCheckCue: (UUID) -> Void
    let onUndoMoveContact: (UUID) -> Void
    let onSquareTapped: (Int, Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> SKView {
        let skView = BoardSKView()
        skView.isOpaque = false
        skView.layer.isOpaque = false
        skView.allowsTransparency = true
        skView.backgroundColor = .clear
        skView.ignoresSiblingOrder = true
        skView.preferredFramesPerSecond = 120

        let scene = XiangqiBoardScene(size: .zero)
        scene.scaleMode = .resizeFill
        scene.backgroundColor = .clear
        configure(scene)
        context.coordinator.scene = scene

        skView.pendingScene = scene
        return skView
    }

    func updateUIView(_ uiView: SKView, context: Context) {
        guard let scene = context.coordinator.scene else { return }
        configure(scene)
    }

    private func configure(_ scene: XiangqiBoardScene) {
        scene.onMoveContact = onMoveContact
        scene.onCheckCue = onCheckCue
        scene.onUndoMoveContact = onUndoMoveContact
        scene.onSquareTapped = onSquareTapped
        scene.updateState(
            board: board,
            theme: theme,
            pieceStyle: pieceStyle,
            isFlipped: isFlipped,
            selected: selected,
            legalMoves: legalMoves,
            lastMove: lastMove,
            coachMove: coachMove,
            inCheckSide: inCheckSide,
            reduceMotion: reduceMotion,
            moveAudioID: moveAudioID,
            moveIsCheck: moveIsCheck,
            openingAnimationID: openingAnimationID,
            undoMove: undoMove,
            undoMoveAudioID: undoMoveAudioID
        )
    }

    private final class BoardSKView: SKView {
        var pendingScene: XiangqiBoardScene?

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let pendingScene, bounds.width > 10, bounds.height > 10 else { return }
            self.pendingScene = nil
            pendingScene.size = bounds.size
            presentScene(pendingScene)
        }
    }

    final class Coordinator {
        var scene: XiangqiBoardScene?
    }
}
