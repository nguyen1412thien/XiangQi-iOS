import CoreText
import SpriteKit
import UIKit

extension XiangqiBoardScene {
    // MARK: - Pieces
    var liftedElevation: CGFloat { reduceMotion ? 0.22 : 1 }

    func rebuildPieces() {
        awaitingMoveContact = false
        movingPiece = nil
        capturedPiece = nil
        piecesLayer.removeAllChildren()
        movingPiecesLayer.removeAllChildren()
        pieceIndicatorsLayer.removeAllChildren()
        pieceNodes.removeAll()

        for r in 0..<10 {
            for c in 0..<9 {
                guard let piece = currentBoard[r][c] else { continue }
                let square = BoardSquare(r: r, c: c)
                let node = makePieceNode(piece: piece, radius: cellSize * 0.44)
                node.position = pointFor(r: r, c: c)
                node.isSelected = selectedSquare == square
                node.zPosition = node.isSelected ? PieceZOrder.selected : PieceZOrder.resting
                setElevation(node.isSelected ? liftedElevation : 0, on: node)
                piecesLayer.addChild(node)
                pieceNodes[square] = node
            }
        }
    }

    func setElevation(_ elevation: CGFloat, on node: PieceNode) {
        node.elevation = elevation
        node.face.position.y = cellSize * 0.15 * elevation
        node.face.setScale(1 + 0.085 * elevation)
        node.shadow.position = CGPoint(x: cellSize * (0.025 + 0.10 * elevation),
                                       y: -cellSize * (0.065 + 0.11 * elevation))
        node.shadow.size = CGSize(width: cellSize * (0.99 + 0.20 * elevation),
                                  height: cellSize * (0.93 + 0.06 * elevation))
        let restingShadowAlpha: CGFloat = currentTheme == .paperMap || currentTheme == .pixel ? 0.46 : 0.37
        node.shadow.alpha = restingShadowAlpha + 0.13 * elevation
    }

    func movePiece(_ piece: PieceNode, to layer: SKNode, zPosition: CGFloat) {
        if piece.parent !== layer {
            let scenePosition = piece.parent?.convert(piece.position, to: self) ?? piece.position
            piece.removeFromParent()
            layer.addChild(piece)
            piece.position = layer.convert(scenePosition, from: self)
        }
        piece.zPosition = zPosition
    }

    func elevationAction(for node: PieceNode, from start: CGFloat, to target: CGFloat, duration: TimeInterval) -> SKAction {
        let action = SKAction.customAction(withDuration: duration) { [weak self] sprite, elapsed in
            guard let self, let piece = sprite as? PieceNode else { return }
            let t = min(1, elapsed / CGFloat(duration))
            self.setElevation(start + (target - start) * t * t * (3 - 2 * t), on: piece)
        }
        return .sequence([action, .run { [weak self, weak node] in
            if let node { self?.setElevation(target, on: node) }
        }])
    }

    func landing(
        for node: PieceNode,
        from elevation: CGFloat,
        isCapture: Bool = false,
        isCheck: Bool = false,
        onContact: (() -> Void)? = nil
    ) -> SKAction {
        if reduceMotion {
            return .sequence([
                .run { onContact?() },
                elevationAction(for: node, from: elevation, to: 0, duration: 0.075)
            ])
        }

        // Press the whole face into the board at contact, then let it recover.
        // The square anchor stays fixed and the shadow stays on the board.
        let duration = isCheck ? (isCapture ? 0.185 : 0.155) : (isCapture ? 0.22 : 0.18)
        let raisedScale = 1 + 0.085 * elevation
        let poses: [(time: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat)] = [
            (0, 0.15 * elevation, raisedScale, raisedScale),
            (
                0.48,
                isCapture ? -0.038 : (isCheck ? -0.035 : -0.023),
                isCapture ? 1.075 : (isCheck ? 1.07 : 1.04),
                isCapture ? 0.925 : (isCheck ? 0.93 : 0.96)
            ),
            (0.74, isCapture ? 0.024 : 0.016, 0.99, 1.015),
            (1, 0, 1, 1)
        ]
        let impact = SKAction.customAction(withDuration: duration) { [weak self] sprite, elapsed in
            guard let self, let piece = sprite as? PieceNode else { return }
            let progress = min(1, elapsed / duration)
            let next = poses.dropFirst().firstIndex { progress <= $0.time } ?? poses.count - 1
            let start = poses[next - 1]
            let end = poses[next]
            let t = (progress - start.time) / (end.time - start.time)
            let eased = t * t * (3 - 2 * t)
            self.setElevation(next == 1 ? elevation * (1 - eased) : 0, on: piece)
            piece.face.position.y = self.cellSize * (start.y + (end.y - start.y) * eased)
            piece.face.xScale = start.width + (end.width - start.width) * eased
            piece.face.yScale = start.height + (end.height - start.height) * eased
        }
        return .sequence([
            .run { onContact?() },
            impact,
            .run { [weak self, weak node] in
                if let node { self?.setElevation(0, on: node) }
            }
        ])
    }

    func updateSelection() {
        for (square, node) in pieceNodes {
            let selected = square == selectedSquare
            guard node !== movingPiece, selected != node.isSelected else { continue }
            node.isSelected = selected
            node.removeAction(forKey: "pose")
            if selected {
                node.zPosition = PieceZOrder.selected
                node.run(elevationAction(for: node, from: node.elevation, to: liftedElevation,
                                         duration: reduceMotion ? 0.08 : 0.16), withKey: "pose")
            } else {
                let duration: TimeInterval = reduceMotion ? 0.06 : 0.11
                node.run(.sequence([
                    elevationAction(for: node, from: node.elevation, to: 0, duration: duration),
                    .run { [weak node] in node?.zPosition = PieceZOrder.resting }
                ]), withKey: "pose")
                if selectedSquare == nil {
                    SoundManager.shared.playSoftMove()
                }
            }
        }
    }

    func reportMoveContact(_ id: UUID) {
        guard lastReportedAudioID != id else { return }
        lastReportedAudioID = id
        DispatchQueue.main.async { [weak self] in self?.onMoveContact?(id) }
    }

    func reportUndoMoveContact(_ id: UUID) {
        guard lastReportedAudioID != id else { return }
        lastReportedAudioID = id
        DispatchQueue.main.async { [weak self] in self?.onUndoMoveContact?(id) }
    }

    func resetPieceAppearance(_ node: PieceNode) {
        node.removeAllActions()
        node.alpha = 1
        node.isSelected = false
        node.face.removeAllActions()
        node.face.position = .zero
        node.face.setScale(1)
        setElevation(0, on: node)
    }

    func finishInFlightAnimationIfNeeded() {
        if let previous = movingPiece {
            resetPieceAppearance(previous)
            if let square = pieceNodes.first(where: { $0.value === previous })?.key {
                previous.position = pointFor(r: square.r, c: square.c)
                movePiece(previous, to: piecesLayer, zPosition: PieceZOrder.resting)
            } else {
                previous.removeFromParent()
            }
            movingPiece = nil
        }
        capturedPiece?.removeAllActions()
        capturedPiece?.removeFromParent()
        capturedPiece = nil
    }

    func prepareMoverForFlight(_ mover: PieceNode) {
        mover.removeAllActions()
        mover.alpha = 1
        mover.isSelected = false
        mover.face.removeAction(forKey: "restore")
        if mover.elevation == 0 {
            mover.face.position = .zero
            mover.face.setScale(1)
        }
        movePiece(mover, to: movingPiecesLayer, zPosition: PieceZOrder.moving)
    }

    func moveTravelDuration(distance: Double, mover: PieceNode) -> TimeInterval {
        if reduceMotion { return 0.12 }
        return min(0.36, 0.22 + 0.022 * distance)
    }

    func travelProgress(_ time: CGFloat) -> CGFloat {
        let t = min(max(time, 0), 1)
        return t * t * t * (t * (t * 6 - 15) + 10)
    }

    func travelAction(to target: CGPoint, duration: TimeInterval, mover: PieceNode) -> SKAction {
        let slide = SKAction.move(to: target, duration: duration)
        slide.timingMode = .easeInEaseOut
        let lift = elevationAction(for: mover, from: mover.elevation, to: liftedElevation,
                                   duration: min(reduceMotion ? 0.08 : 0.14, duration))
        return .group([slide, lift])
    }
}
