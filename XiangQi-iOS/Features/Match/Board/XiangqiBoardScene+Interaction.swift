import SpriteKit
import UIKit

extension XiangqiBoardScene {
    var dragThreshold: CGFloat { cellSize * 0.22 }
    var dragFingerOffset: CGFloat { cellSize * 0.35 }
    var draggedNode: PieceNode? {
        dragSession?.isDragging == true ? dragSession?.node : nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard dragSession == nil, !awaitingMoveContact, !undoChainActive,
              let touch = touches.first else { return }
        let loc = touch.location(in: self)

        if canInteract,
           let sq = squareFor(point: loc),
           let piece = currentBoard[sq.r][sq.c],
           piece.side == activeTurn,
           let node = pieceNodes[sq],
           node !== movingPiece {
            let wasAlreadySelected = (selectedSquare == sq)
            dragSession = DragSession(
                touch: touch,
                origin: sq,
                node: node,
                startPoint: loc,
                wasAlreadySelected: wasAlreadySelected
            )
            if !wasAlreadySelected {
                onSquareTapped?(sq.r, sq.c)
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard var session = dragSession, touches.contains(session.touch) else { return }
        let loc = session.touch.location(in: self)

        if !session.isDragging {
            guard hypot(loc.x - session.startPoint.x, loc.y - session.startPoint.y) >= dragThreshold else {
                return
            }
            session.isDragging = true
            dragSession = session
            startDragging(session.node)
        }

        session.node.position = CGPoint(x: loc.x, y: loc.y + dragFingerOffset)
        let candidate = squareFor(point: session.node.position)
        let validHover = candidate.flatMap { sq in
            legalMoves.contains(where: { $0.toR == sq.r && $0.toC == sq.c }) ? sq : nil
        }

        if validHover != session.hoveredSquare {
            session.hoveredSquare = validHover
            dragSession = session
            updateDragHoverHighlight(at: validHover)
            if validHover != nil {
                SoundManager.shared.selectionChanged()
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let session = dragSession {
            guard touches.contains(session.touch) else { return }
            let loc = session.touch.location(in: self)

            if session.isDragging {
                let target = squareFor(point: session.node.position)
                clearDragHoverHighlight()

                if let target,
                   target != session.origin,
                   legalMoves.contains(where: { $0.toR == target.r && $0.toC == target.c }) {
                    dragSession = nil
                    pendingDraggedDrop = true
                    onPieceDragged?(session.origin, target)
                } else {
                    dragSession = nil
                    snapBackDraggedPiece(session, animated: true)
                    if target == nil {
                        onDeselect?()
                    } else if target != session.origin {
                        SoundManager.shared.playInvalidMove()
                    }
                }
            } else {
                dragSession = nil
                if session.wasAlreadySelected, squareFor(point: loc) == session.origin {
                    onSquareTapped?(session.origin.r, session.origin.c)
                }
            }
            return
        }

        guard let touch = touches.first else { return }
        let loc = touch.location(in: self)
        if let sq = squareFor(point: loc) {
            onSquareTapped?(sq.r, sq.c)
        } else {
            onDeselect?()
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let session = dragSession, touches.contains(session.touch) {
            cancelDrag(animated: true)
        }
    }

    private func startDragging(_ node: PieceNode) {
        node.removeAction(forKey: "pose")
        node.removeAction(forKey: "wood-shadow")
        node.outline?.removeFromParent()
        node.outline = nil
        movePiece(node, to: movingPiecesLayer, zPosition: PieceZOrder.moving)
        setElevation(liftedElevation, on: node)
        if let woodArt = node.woodArt, !reduceMotion, woodArt.pose != .lift {
            woodArt.show(.lift, animated: true)
        }
    }

    func cancelDrag(animated: Bool) {
        clearDragHoverHighlight()
        guard let session = dragSession else { return }
        dragSession = nil
        if session.isDragging {
            snapBackDraggedPiece(session, animated: animated)
        }
    }

    private func snapBackDraggedPiece(_ session: DragSession, animated: Bool) {
        let node = session.node
        let originPoint = pointFor(r: session.origin.r, c: session.origin.c)
        let targetZ = selectedSquare == session.origin ? PieceZOrder.selected : PieceZOrder.resting
        movePiece(node, to: piecesLayer, zPosition: targetZ)
        node.removeAction(forKey: "drag-snap")
        if animated && !reduceMotion {
            let move = SKAction.move(to: originPoint, duration: 0.12)
            move.timingMode = .easeOut
            node.run(move, withKey: "drag-snap")
        } else {
            node.position = originPoint
        }
        updateSelection()
        updatePieceOutlines()
    }

    private func updateDragHoverHighlight(at square: BoardSquare?) {
        clearDragHoverHighlight()
        guard let square else { return }
        let node: SKNode
        if currentTheme == .woodGrain,
           let ring = woodGrainRing(scale: 1.12, tint: boardColor(0xf59e0b)) {
            node = ring
        } else {
            let outline = pieceOutline(radius: cellSize * 0.48)
            outline.strokeColor = boardColor(0xf59e0b)
            outline.lineWidth = cellSize * 0.07
            outline.fillColor = boardColor(0xf59e0b, alpha: 0.12)
            node = outline
        }
        node.position = pointFor(r: square.r, c: square.c)
        node.zPosition = 2
        pieceIndicatorsLayer.addChild(node)
        dragHoverNode = node
    }

    private func clearDragHoverHighlight() {
        dragHoverNode?.removeFromParent()
        dragHoverNode = nil
    }
}
