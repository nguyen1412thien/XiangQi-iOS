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
    let undoMoves: [Move]
    let undoMoveAudioID: UUID?
    let onMoveContact: (UUID) -> Void
    let onUndoMoveContact: (UUID) -> Void
    let onSquareTapped: (Int, Int) -> Void
    let canInteract: Bool
    let activeTurn: Side
    let countdownNumber: Int?
    let onPieceDragged: (BoardSquare, BoardSquare) -> Void
    let onDeselect: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> SKView {
        let skView = BoardSKView()
        skView.isOpaque = false
        skView.layer.isOpaque = false
        skView.allowsTransparency = true
        skView.backgroundColor = .clear
        skView.ignoresSiblingOrder = false
        skView.preferredFramesPerSecond = 60
        skView.isMultipleTouchEnabled = false

        let scene = XiangqiBoardScene(size: .zero)
        scene.scaleMode = .resizeFill
        scene.backgroundColor = .clear
        configure(scene)
        context.coordinator.scene = scene

        skView.pendingScene = scene
        return skView
    }

    func updateUIView(_ uiView: SKView, context: Context) {
        if uiView.isPaused { uiView.isPaused = false }
        guard let scene = context.coordinator.scene else { return }
        scene.isPaused = false
        configure(scene)
    }

    private func configure(_ scene: XiangqiBoardScene) {
        scene.onMoveContact = onMoveContact
        scene.onUndoMoveContact = onUndoMoveContact
        scene.onSquareTapped = onSquareTapped
        scene.onPieceDragged = onPieceDragged
        scene.onDeselect = onDeselect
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
            undoMoves: undoMoves,
            undoMoveAudioID: undoMoveAudioID,
            canInteract: canInteract,
            activeTurn: activeTurn,
            countdownNumber: countdownNumber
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
