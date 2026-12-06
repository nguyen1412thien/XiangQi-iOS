import CoreText
import SpriteKit
import UIKit

extension XiangqiBoardScene {
    func inferSingleMove(from prev: [[Piece?]], to next: [[Piece?]]) -> Move? {
        var fromSq: (r: Int, c: Int)?
        var toSq: (r: Int, c: Int)?
        for r in 0..<10 {
            for c in 0..<9 {
                let a = prev[r][c], b = next[r][c]
                if a == b { continue }
                if a != nil && b == nil {
                    if fromSq != nil { return nil }
                    fromSq = (r, c)
                } else if b != nil {
                    if toSq != nil { return nil }
                    toSq = (r, c)
                }
            }
        }
        guard let f = fromSq, let t = toSq, next[t.r][t.c] == prev[f.r][f.c] else { return nil }
        return Move(fromR: f.r, fromC: f.c, toR: t.r, toC: t.c)
    }

    func animatableMove(prev: [[Piece?]], next: [[Piece?]], hint: Move?) -> Move? {
        if let h = hint, prev[h.fromR][h.fromC] != nil,
           XiangqiEngine.applyMove(prev, move: h) == next { return h }
        return inferSingleMove(from: prev, to: next)
    }

    /// states[0] = board sau khi lùi; states[i+1] = applyMove(states[i], moves[i]).
    func undoStates(from board: [[Piece?]], moves: [Move]) -> [[[Piece?]]]? {
        var states: [[[Piece?]]] = [board]
        var current = board
        for move in moves {
            guard current[move.fromR][move.fromC] != nil else { return nil }
            current = XiangqiEngine.applyMove(current, move: move)
            states.append(current)
        }
        return states
    }

    /// Lùi move `moves[index]` rồi đệ quy tới index-1. Ply mới nhất lùi trước.
    func runUndoStep(_ moves: [Move], states: [[[Piece?]]], index: Int, audioID: UUID?) {
        let move = moves[index]
        let isFinal = index == 0
        guard let mover = pieceNodes[BoardSquare(r: move.toR, c: move.toC)] else {
            undoChainActive = false
            awaitingMoveContact = false
            rebuildPieces()
            if let audioID { reportUndoMoveContact(audioID) }
            rebuildMoveTrail()
            rebuildHints()
            return
        }
        undoChainActive = !isFinal
        animateUndo(
            move,
            mover: mover,
            restoredPiece: states[index][move.toR][move.toC],
            audioID: isFinal ? audioID : nil,
            onFinished: isFinal ? nil : { [weak self] in
                self?.runUndoStep(moves, states: states, index: index - 1, audioID: audioID)
            }
        )
    }

    func animateUndo(
        _ move: Move,
        mover: PieceNode,
        restoredPiece: Piece?,
        audioID: UUID?,
        onFinished: (() -> Void)? = nil
    ) {
        let isIntermediate = onFinished != nil
        awaitingMoveContact = true
        if currentTheme == .woodGrain { rebuildMoveTrail() }
        let source = BoardSquare(r: move.fromR, c: move.fromC)
        let destination = BoardSquare(r: move.toR, c: move.toC)

        finishInFlightAnimationIfNeeded()

        pieceNodes.removeValue(forKey: destination)
        pieceNodes.removeValue(forKey: source)?.removeFromParent()
        pieceNodes[source] = mover
        movingPiece = mover
        prepareMoverForFlight(mover)

        if let restoredPiece {
            let restoredNode = makePieceNode(piece: restoredPiece, radius: cellSize * 0.44)
            restoredNode.position = pointFor(r: destination.r, c: destination.c)
            setElevation(0, on: restoredNode)
            restoredNode.alpha = 0
            restoredNode.face.setScale(0.88)
            restoredNode.zPosition = PieceZOrder.resting
            piecesLayer.addChild(restoredNode)
            pieceNodes[destination] = restoredNode
            let appearDuration = min(0.12, reduceMotion ? 0.08 : 0.12)
            restoredNode.run(.group([
                .fadeIn(withDuration: appearDuration),
                .run { [weak restoredNode] in
                    restoredNode?.face.run(.scale(to: 1, duration: appearDuration), withKey: "restore")
                }
            ]), withKey: "restore")
        }

        let target = pointFor(r: source.r, c: source.c)
        let distance = Double(hypot(target.x - mover.position.x, target.y - mover.position.y) / cellSize)
        let travel = moveTravelDuration(distance: distance, mover: mover)
        let motion = travelAction(to: target, duration: travel, mover: mover)

        mover.run(.sequence([
            motion,
            .run { [weak self, weak mover] in
                guard let self, let mover else { return }
                mover.position = target
                guard !isIntermediate else { return }
                self.awaitingMoveContact = false
                if self.currentTheme == .woodGrain { self.rebuildMoveTrail() }
                self.rebuildHints()
            },
            landing(
                for: mover,
                from: liftedElevation,
                isCapture: restoredPiece != nil,
                onContact: { [weak self] in
                    guard let self, let audioID else { return }
                    self.reportUndoMoveContact(audioID)
                }
            ),
            .run { [weak self, weak mover] in
                guard let self, let mover else { return }
                self.movePiece(mover, to: self.piecesLayer, zPosition: PieceZOrder.resting)
                if self.movingPiece === mover { self.movingPiece = nil }
                self.updateSelection()
                self.updatePieceOutlines()
                if !isIntermediate { self.flushDeferredRelayout() }
                onFinished?()
            }
        ]), withKey: "flight")
    }

    func animateMove(_ move: Move, mover: PieceNode, audioID: UUID?, isCheck: Bool) {
        awaitingMoveContact = true
        if currentTheme == .woodGrain { rebuildMoveTrail() }
        let source = BoardSquare(r: move.fromR, c: move.fromC)
        let destination = BoardSquare(r: move.toR, c: move.toC)

        finishInFlightAnimationIfNeeded()

        capturedPiece = pieceNodes.removeValue(forKey: destination)
        capturedPiece?.outline?.removeFromParent()
        capturedPiece?.outline = nil
        if let capturedPiece {
            resetPieceAppearance(capturedPiece)
            capturedPiece.zPosition = PieceZOrder.captured
        }

        pieceNodes.removeValue(forKey: source)
        pieceNodes[destination] = mover
        movingPiece = mover
        prepareMoverForFlight(mover)

        let isDraggedDrop = pendingDraggedDrop
        pendingDraggedDrop = false

        let isCapture = capturedPiece != nil
        let target = pointFor(r: destination.r, c: destination.c)
        let travel: TimeInterval
        if isDraggedDrop {
            travel = reduceMotion ? 0.04 : 0.06
        } else {
            let distance = Double(hypot(target.x - mover.position.x, target.y - mover.position.y) / cellSize)
            let baseTravel = moveTravelDuration(distance: distance, mover: mover)
            let checkSpeedFactor = reduceMotion ? 0.86 : (mover.woodArt == nil ? 0.74 : 0.92)
            travel = isCheck ? baseTravel * checkSpeedFactor : baseTravel
        }
        let motion = travelAction(to: target, duration: travel, mover: mover)

        mover.run(.sequence([
            motion,
            .run { [weak self, weak mover] in
                guard let self, let mover else { return }
                mover.position = target
                self.capturedPiece?.removeFromParent()
                self.capturedPiece = nil
                self.awaitingMoveContact = false
                if self.currentTheme == .woodGrain { self.rebuildMoveTrail() }
                self.rebuildHints()
            },
            landing(
                for: mover,
                from: liftedElevation,
                isCapture: isCapture,
                isCheck: isCheck,
                onContact: { [weak self] in
                    guard let self, let audioID else { return }
                    self.reportMoveContact(audioID)
                }
            ),
            .run { [weak self, weak mover] in
                guard let self, let mover else { return }
                self.movePiece(mover, to: self.piecesLayer, zPosition: PieceZOrder.resting)
                if self.movingPiece === mover { self.movingPiece = nil }
                self.updateSelection()
                self.updatePieceOutlines()
                self.flushDeferredRelayout()
            }
        ]), withKey: "flight")
    }
}
