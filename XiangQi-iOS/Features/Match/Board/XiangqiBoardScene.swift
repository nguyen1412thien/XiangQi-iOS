import CoreText
import SpriteKit
import UIKit

@MainActor
final class XiangqiBoardScene: SKScene {
    var onMoveContact: ((UUID) -> Void)?
    var onUndoMoveContact: ((UUID) -> Void)?
    var awaitingMoveContact = false
    /// true khi đang ở giữa chuỗi undo nhiều bước (pieceNodes đang ở trạng thái trung gian).
    var undoChainActive = false
    var lastReportedAudioID: UUID?

    var onSquareTapped: ((Int, Int) -> Void)?
    var onPieceDragged: ((BoardSquare, BoardSquare) -> Void)?
    var onDeselect: (() -> Void)?
    var canInteract = true
    var activeTurn: Side = .red

    struct DragSession {
        let touch: UITouch
        let origin: BoardSquare
        let node: PieceNode
        let startPoint: CGPoint
        let wasAlreadySelected: Bool
        var isDragging = false
        var hoveredSquare: BoardSquare?
    }

    var dragSession: DragSession?
    var dragHoverNode: SKNode?
    var pendingDraggedDrop = false

    let ambienceLayer = SKNode()
    let boardLayer = SKNode()
    let moveTrailLayer = SKNode()
    let hintsLayer = SKNode()
    let pieceIndicatorsLayer = SKNode()
    let piecesLayer = SKNode()
    let movingPiecesLayer = SKNode()
    let captureHintsLayer = SKNode()
    let countdownLayer = SKNode()

    var cellSize: CGFloat = 36
    var boardOrigin: CGPoint = .zero

    var currentBoard: [[Piece?]] = XiangqiEngine.createInitialBoard()
    var currentTheme: VisualTheme = .classic
    var currentPieceStyle: PieceStyle = .calligraphy
    var isFlipped: Bool = false
    var reduceMotion = false
    var selectedSquare: BoardSquare? = nil
    var legalMoves: [Move] = []
    var lastMove: Move? = nil
    var coachMove: Move? = nil
    var inCheckSide: Side? = nil
    var countdownNumber: Int? = nil

    var pieceNodes: [BoardSquare: PieceNode] = [:]
    var movingPiece: PieceNode?
    var capturedPiece: PieceNode?
    var checkAura: SKNode?

    final class PieceNode: SKNode {
        let face = SKNode()
        let shadow: SKSpriteNode
        var outline: SKNode?
        var woodArt: WoodGrainArt.PieceArt?
        var elevation: CGFloat = 0
        var isSelected = false

        init(shadowTexture: SKTexture) {
            shadow = SKSpriteNode(texture: shadowTexture)
            super.init()
            shadow.zPosition = 0
            face.zPosition = 1
            addChild(shadow)
            addChild(face)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    }

    enum PieceZOrder {
        static let captured: CGFloat = 0
        static let resting: CGFloat = 1
        static let selected: CGFloat = 4
        static let moving: CGFloat = 1
    }

    lazy var shadowTexture: SKTexture = {
        let size = CGSize(width: 128, height: 128)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let colors = [UIColor.black.cgColor, UIColor.black.withAlphaComponent(0).cgColor]
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: colors as CFArray, locations: [0.34, 1])!
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            context.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                                 endCenter: center, endRadius: size.width / 2, options: [])
        }
        return SKTexture(image: image)
    }()
    var lightGlyphs: [String: SKTexture] = [:]
    var thaoThuCacheStyle: (theme: VisualTheme, cellSize: CGFloat, scale: CGFloat)?
    var thaoThuTextures: [String: (texture: SKTexture, size: CGSize)] = [:]
    var texturedDiscs: [String: SKTexture] = [:]
    var cachedAmbienceMoteTexture: SKTexture?
    var legalDotCache: (theme: VisualTheme, cellSize: CGFloat, texture: SKTexture)?
    lazy var redDisc = makeDiscTexture(isRed: true)
    lazy var blackDisc = makeDiscTexture(isRed: false)
    var didSetupLayers = false
    var needsLayoutRebuild = false
    var openingAnimationID: UUID?
    var openingAnimationRequestID: UUID?
    var pendingOpeningSquares: [BoardSquare] = []

    override func didMove(to view: SKView) {
        backgroundColor = .clear
        if !didSetupLayers {
            didSetupLayers = true
            addChild(ambienceLayer)
            addChild(boardLayer)
            addChild(moveTrailLayer)
            addChild(hintsLayer)
            addChild(pieceIndicatorsLayer)
            addChild(piecesLayer)
            addChild(movingPiecesLayer)
            addChild(captureHintsLayer)
            addChild(countdownLayer)
            ambienceLayer.zPosition = 0
            boardLayer.zPosition = 10
            moveTrailLayer.zPosition = 31
            hintsLayer.zPosition = 30
            pieceIndicatorsLayer.zPosition = 34
            piecesLayer.zPosition = 40
            movingPiecesLayer.zPosition = 50
            captureHintsLayer.zPosition = 60
            countdownLayer.zPosition = 80
        }
        recomputeGeometry()
        rebuildBoard()
        rebuildPieces()
        rebuildMoveTrail()
        rebuildHints()
        rebuildAmbience()
        rebuildCountdownOverlay(animated: false)
        animateOpeningIfNeeded()
    }

    func relayoutAndRebuild() {
        cancelDrag(animated: false)
        recomputeGeometry()
        rebuildBoard()
        rebuildPieces()
        rebuildMoveTrail()
        rebuildHints()
        rebuildAmbience()
        rebuildCountdownOverlay(animated: false)
    }

    func flushDeferredRelayout() {
        if needsLayoutRebuild, movingPiece == nil, !awaitingMoveContact, !undoChainActive {
            needsLayoutRebuild = false
            relayoutAndRebuild()
        }
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard didSetupLayers, size.width > 10, size.height > 10,
              abs(size.width - oldSize.width) > 0.5 || abs(size.height - oldSize.height) > 0.5 else { return }
        if movingPiece != nil || awaitingMoveContact || undoChainActive {
            needsLayoutRebuild = true
            return
        }
        relayoutAndRebuild()
    }

    func updateState(
        board: [[Piece?]],
        theme: VisualTheme,
        pieceStyle: PieceStyle,
        isFlipped: Bool,
        selected: BoardSquare?,
        legalMoves: [Move],
        lastMove: Move?,
        coachMove: Move?,
        inCheckSide: Side?,
        reduceMotion: Bool,
        moveAudioID: UUID?,
        moveIsCheck: Bool,
        openingAnimationID: UUID,
        undoMoves: [Move],
        undoMoveAudioID: UUID?,
        canInteract: Bool,
        activeTurn: Side,
        countdownNumber: Int? = nil
    ) {
        self.canInteract = canInteract
        self.activeTurn = activeTurn
        if !canInteract {
            cancelDrag(animated: false)
        }

        let themeChanged = theme != currentTheme
        let styleChanged = pieceStyle != currentPieceStyle
        let flipChanged = isFlipped != self.isFlipped
        let boardChanged = board != currentBoard
        let countdownChanged = countdownNumber != self.countdownNumber
        let trailChanged = themeChanged || flipChanged || lastMove != self.lastMove
            || (theme != .woodGrain && lastMove.map { board[$0.toR][$0.toC]?.side != currentBoard[$0.toR][$0.toC]?.side } == true)
        let motionChanged = reduceMotion != self.reduceMotion
        let selectionChanged = selected != selectedSquare
        let piecesChanged = themeChanged || styleChanged || flipChanged || motionChanged
        let openingChanged = openingAnimationID != self.openingAnimationID
        let hintsChanged = openingChanged || piecesChanged || boardChanged || selectionChanged
            || legalMoves != self.legalMoves || lastMove != self.lastMove
            || coachMove != self.coachMove || inCheckSide != self.inCheckSide || countdownChanged
        guard hintsChanged else { return }

        let oldCountdown = self.countdownNumber
        self.countdownNumber = countdownNumber

        let prevBoard = currentBoard
        self.reduceMotion = reduceMotion
        self.openingAnimationID = openingAnimationID

        currentBoard = board
        currentTheme = theme
        currentPieceStyle = pieceStyle
        self.isFlipped = isFlipped
        self.selectedSquare = selected
        self.legalMoves = legalMoves
        self.lastMove = lastMove
        self.coachMove = coachMove
        self.inCheckSide = inCheckSide

        guard didSetupLayers else { return }
        if countdownChanged || themeChanged || styleChanged {
            rebuildCountdownOverlay(animated: countdownNumber != oldCountdown)
        }
        let wasAwaitingMoveContact = awaitingMoveContact

        if themeChanged || styleChanged || flipChanged {
            if themeChanged { recomputeGeometry() }
            rebuildBoard()
        }
        if themeChanged || motionChanged {
            rebuildAmbience()
        }
        if piecesChanged {
            #if DEBUG
            print("[BoardScene] updateState: rebuild: piecesChanged reduceMotion=\(reduceMotion)")
            #endif
            cancelDrag(animated: false)
            awaitingMoveContact = false
            undoChainActive = false
            rebuildPieces()
            if let moveAudioID { reportMoveContact(moveAudioID) }
            if let undoMoveAudioID { reportUndoMoveContact(undoMoveAudioID) }
        } else if boardChanged {
            cancelDrag(animated: false)
            if undoChainActive {
                #if DEBUG
                print("[BoardScene] updateState: rebuild: undoChainActive reduceMotion=\(reduceMotion)")
                #endif
                undoChainActive = false
                awaitingMoveContact = false
                rebuildPieces()
                if let moveAudioID { reportMoveContact(moveAudioID) }
                if let undoMoveAudioID { reportUndoMoveContact(undoMoveAudioID) }
            } else if !undoMoves.isEmpty,
                      let states = undoStates(from: board, moves: undoMoves),
                      states.last == prevBoard {
                #if DEBUG
                print("[BoardScene] updateState: animate undo reduceMotion=\(reduceMotion)")
                #endif
                runUndoStep(undoMoves, states: states, index: undoMoves.count - 1, audioID: undoMoveAudioID)
            } else if let move = animatableMove(prev: prevBoard, next: board, hint: lastMove),
                      let mover = pieceNodes[BoardSquare(r: move.fromR, c: move.fromC)] {
                #if DEBUG
                print("[BoardScene] updateState: animate reduceMotion=\(reduceMotion)")
                #endif
                animateMove(
                    move,
                    mover: mover,
                    audioID: moveAudioID,
                    isCheck: moveIsCheck
                )
            } else {
                #if DEBUG
                print("[BoardScene] updateState: rebuild: no animatable move reduceMotion=\(reduceMotion)")
                #endif
                awaitingMoveContact = false
                rebuildPieces()
                if let moveAudioID { reportMoveContact(moveAudioID) }
                if let undoMoveAudioID { reportUndoMoveContact(undoMoveAudioID) }
            }
        }
        if openingChanged || themeChanged { animateOpeningIfNeeded() }
        updateSelection()
        if trailChanged || (wasAwaitingMoveContact && !awaitingMoveContact) {
            rebuildMoveTrail()
        }
        rebuildHints()
    }

    // MARK: - Geometry
    func recomputeGeometry() {
        // Fit the outer board, including its 0.74-cell border on each side.
        let availableWidth = max(1, size.width - 8)
        let availableHeight = max(1, size.height - 18)
        let boardHeightInCells = currentTheme == .woodGrain ? 10.92 : 10.48
        cellSize = min(availableWidth / 9.48, availableHeight / boardHeightInCells)
        let gridW = cellSize * 8
        let gridH = cellSize * 9
        boardOrigin = CGPoint(
            x: (size.width - gridW) / 2,
            y: (size.height - gridH) / 2 - 6
        )
    }

    func pointFor(r: Int, c: Int) -> CGPoint {
        let dispC = isFlipped ? (8 - c) : c
        let dispR = isFlipped ? r : (9 - r)
        return CGPoint(
            x: boardOrigin.x + CGFloat(dispC) * cellSize,
            y: boardOrigin.y + CGFloat(dispR) * cellSize
        )
    }

    func squareFor(point: CGPoint) -> BoardSquare? {
        let relX = point.x - boardOrigin.x
        let relY = point.y - boardOrigin.y
        let dispC = Int((relX / cellSize).rounded())
        let dispR = Int((relY / cellSize).rounded())
        guard dispC >= 0, dispC <= 8, dispR >= 0, dispR <= 9 else { return nil }
        let targetPt = CGPoint(
            x: boardOrigin.x + CGFloat(dispC) * cellSize,
            y: boardOrigin.y + CGFloat(dispR) * cellSize
        )
        let dist = hypot(point.x - targetPt.x, point.y - targetPt.y)
        guard dist <= cellSize * 0.56 else { return nil }
        let c = isFlipped ? (8 - dispC) : dispC
        let r = isFlipped ? dispR : (9 - dispR)
        return BoardSquare(r: r, c: c)
    }
}
