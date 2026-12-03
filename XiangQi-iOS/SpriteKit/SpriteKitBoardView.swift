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
    let onSquareTapped: (Int, Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> SKView {
        let skView = SKView()
        skView.isOpaque = false
        skView.layer.isOpaque = false
        skView.allowsTransparency = true
        skView.backgroundColor = .clear
        skView.ignoresSiblingOrder = true
        skView.preferredFramesPerSecond = 120

        let scene = XiangqiBoardScene(size: CGSize(width: 400, height: 460))
        scene.scaleMode = .resizeFill
        scene.backgroundColor = .clear
        scene.onSquareTapped = onSquareTapped
        context.coordinator.scene = scene

        skView.presentScene(scene)
        return skView
    }

    func updateUIView(_ uiView: SKView, context: Context) {
        uiView.isOpaque = false
        uiView.layer.isOpaque = false
        uiView.backgroundColor = .clear
        guard let scene = context.coordinator.scene else { return }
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
            reduceMotion: reduceMotion
        )
    }

    final class Coordinator {
        var scene: XiangqiBoardScene?
    }
}
