import CoreText
import SpriteKit
import UIKit

@MainActor
final class XiangqiBoardScene: SKScene {
    var onMoveContact: ((UUID) -> Void)?
    var onUndoMoveContact: ((UUID) -> Void)?
    private var awaitingMoveContact = false

    var onSquareTapped: ((Int, Int) -> Void)?

    private let ambienceLayer = SKNode()
    private let boardLayer = SKNode()
    private let moveTrailLayer = SKNode()
    private let hintsLayer = SKNode()
    private let pieceIndicatorsLayer = SKNode()
    private let piecesLayer = SKNode()
    private let movingPiecesLayer = SKNode()
    private let captureHintsLayer = SKNode()

    private var cellSize: CGFloat = 36
    private var boardOrigin: CGPoint = .zero

    private var currentBoard: [[Piece?]] = XiangqiEngine.createInitialBoard()
    private var currentTheme: VisualTheme = .classic
    private var currentPieceStyle: PieceStyle = .calligraphy
    private var isFlipped: Bool = false
    private var reduceMotion = false
    private var selectedSquare: BoardSquare? = nil
    private var legalMoves: [Move] = []
    private var lastMove: Move? = nil
    private var coachMove: Move? = nil
    private var inCheckSide: Side? = nil

    private var pieceNodes: [BoardSquare: PieceNode] = [:]
    private var movingPiece: PieceNode?
    private var capturedPiece: PieceNode?
    private var checkAura: SKNode?

    private final class PieceNode: SKNode {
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

    private enum PieceZOrder {
        static let captured: CGFloat = 0
        static let resting: CGFloat = 1
        static let selected: CGFloat = 4
        static let moving: CGFloat = 1
    }

    private lazy var shadowTexture: SKTexture = {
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
    private var lightGlyphs: [String: SKTexture] = [:]
    private var thaoThuCacheStyle: (theme: VisualTheme, cellSize: CGFloat, scale: CGFloat)?
    private var thaoThuTextures: [String: (texture: SKTexture, size: CGSize)] = [:]
    private var texturedDiscs: [String: SKTexture] = [:]
    private var cachedAmbienceMoteTexture: SKTexture?
    private var legalDotCache: (theme: VisualTheme, cellSize: CGFloat, texture: SKTexture)?
    private lazy var redDisc = makeDiscTexture(isRed: true)
    private lazy var blackDisc = makeDiscTexture(isRed: false)
    private var didSetupLayers = false
    private var openingAnimationID: UUID?
    private var openingAnimationRequestID: UUID?
    private var pendingOpeningSquares: [BoardSquare] = []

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
            ambienceLayer.zPosition = 0
            boardLayer.zPosition = 10
            moveTrailLayer.zPosition = 31
            hintsLayer.zPosition = 30
            pieceIndicatorsLayer.zPosition = 34
            piecesLayer.zPosition = 40
            movingPiecesLayer.zPosition = 50
            captureHintsLayer.zPosition = 60
        }
        recomputeGeometry()
        rebuildBoard()
        rebuildPieces()
        rebuildMoveTrail()
        rebuildHints()
        rebuildAmbience()
        animateOpeningIfNeeded()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard didSetupLayers, oldSize != size, size.width > 10, size.height > 10 else { return }
        recomputeGeometry()
        rebuildBoard()
        rebuildPieces()
        rebuildMoveTrail()
        rebuildHints()
        rebuildAmbience()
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
        undoMove: Move?,
        undoMoveAudioID: UUID?
    ) {
        let themeChanged = theme != currentTheme
        let styleChanged = pieceStyle != currentPieceStyle
        let flipChanged = isFlipped != self.isFlipped
        let boardChanged = board != currentBoard
        let trailChanged = themeChanged || flipChanged || lastMove != self.lastMove
            || lastMove.map { board[$0.toR][$0.toC]?.side != currentBoard[$0.toR][$0.toC]?.side } == true
        let motionChanged = reduceMotion != self.reduceMotion
        let selectionChanged = selected != selectedSquare
        let piecesChanged = themeChanged || styleChanged || flipChanged || motionChanged
        let openingChanged = openingAnimationID != self.openingAnimationID
        let hintsChanged = openingChanged || piecesChanged || boardChanged || selectionChanged
            || legalMoves != self.legalMoves || lastMove != self.lastMove
            || coachMove != self.coachMove || inCheckSide != self.inCheckSide
        guard hintsChanged else { return }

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

        if themeChanged || styleChanged || flipChanged {
            if themeChanged { recomputeGeometry() }
            rebuildBoard()
        }
        if themeChanged || motionChanged {
            rebuildAmbience()
        }
        if piecesChanged {
            awaitingMoveContact = false
            rebuildPieces()
            if let moveAudioID { reportMoveContact(moveAudioID) }
            if let undoMoveAudioID { reportUndoMoveContact(undoMoveAudioID) }
        } else if boardChanged {
            if let undoMove,
               XiangqiEngine.applyMove(board, move: undoMove) == prevBoard,
               let mover = pieceNodes[BoardSquare(r: undoMove.toR, c: undoMove.toC)] {
                animateUndo(
                    undoMove,
                    mover: mover,
                    restoredPiece: board[undoMove.toR][undoMove.toC],
                    audioID: undoMoveAudioID
                )
            } else if let move = lastMove,
               prevBoard[move.fromR][move.fromC] != nil,
               XiangqiEngine.applyMove(prevBoard, move: move) == board,
               let mover = pieceNodes[BoardSquare(r: move.fromR, c: move.fromC)] {
                animateMove(
                    move,
                    mover: mover,
                    audioID: moveAudioID,
                    isCheck: moveIsCheck
                )
            } else {
                awaitingMoveContact = false
                rebuildPieces()
                if let moveAudioID { reportMoveContact(moveAudioID) }
                if let undoMoveAudioID { reportUndoMoveContact(undoMoveAudioID) }
            }
        }
        if openingChanged || themeChanged { animateOpeningIfNeeded() }
        updateSelection()
        if trailChanged {
            rebuildMoveTrail()
        }
        rebuildHints()
    }

    // MARK: - Geometry
    private func recomputeGeometry() {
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

    private func pointFor(r: Int, c: Int) -> CGPoint {
        let dispC = isFlipped ? (8 - c) : c
        let dispR = isFlipped ? r : (9 - r)
        return CGPoint(
            x: boardOrigin.x + CGFloat(dispC) * cellSize,
            y: boardOrigin.y + CGFloat(dispR) * cellSize
        )
    }

    private func squareFor(point: CGPoint) -> BoardSquare? {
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

    // MARK: - Touch Handling
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let loc = touch.location(in: self)
        if let sq = squareFor(point: loc) {
            onSquareTapped?(sq.r, sq.c)
        }
    }

    // MARK: - Board Drawing
    private func boardColor(_ rgb: UInt32, alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: alpha)
    }

    private var boardInk: UInt32 {
        switch currentTheme {
        case .classic, .woodGrain: 0x4e3518
        case .pixel: 0xb2ab98
        case .paperMap: 0x3b2616
        case .nulltale: 0xd4945e
        }
    }

    private func rebuildBoard() {
        boardLayer.removeAllChildren()
        let grid = CGRect(origin: boardOrigin, size: CGSize(width: cellSize * 8, height: cellSize * 9))
        if currentTheme == .woodGrain, let texture = WoodGrainArt.texture("grain-board") {
            // The outer grid lines are at x=42...586 and y=61...669 in the source image.
            let scaleX = grid.width / 544
            let scaleY = grid.height / 608
            let sprite = SKSpriteNode(texture: texture, size: CGSize(width: 628 * scaleX, height: 730 * scaleY))
            sprite.position = CGPoint(x: grid.midX, y: grid.midY)
            boardLayer.addChild(sprite)
        } else {
            drawBoardSurface(around: grid)
            drawGrid(in: grid)
        }
        drawBoardLabels(in: grid)
        flattenBoardLayer()
    }

    private func flattenBoardLayer() {
        guard let skView = view else { return }
        let bounds = boardLayer.calculateAccumulatedFrame()
        guard bounds.width > 10, bounds.height > 10 else { return }
        if let texture = skView.texture(from: boardLayer, crop: bounds) {
            boardLayer.removeAllChildren()
            let sprite = SKSpriteNode(texture: texture, size: bounds.size)
            sprite.position = CGPoint(x: bounds.midX, y: bounds.midY)
            boardLayer.addChild(sprite)
        }
    }

    private func drawBoardSurface(around grid: CGRect) {
        let panel = grid.insetBy(dx: -cellSize * 0.68, dy: -cellSize * 0.76)
        let fill: UInt32
        let rim: UInt32
        let radius: CGFloat
        switch currentTheme {
        case .classic, .woodGrain: (fill, rim, radius) = (0xe7c083, 0x8a5e2c, cellSize * 0.19)
        case .pixel: (fill, rim, radius) = (0x6b675c, 0x4a463d, cellSize * 0.048)
        case .paperMap: (fill, rim, radius) = (0xdfd0b0, 0x593b22, cellSize * 0.072)
        case .nulltale: (fill, rim, radius) = (0x221824, 0x99524f, cellSize * 0.048)
        }

        let rimWidth = cellSize * (currentTheme == .classic ? 0.05 : 0.072)
        let shadowOffset = cellSize * 0.11
        let shadow = SKShapeNode(rect: panel.offsetBy(dx: currentTheme == .classic ? 0 : shadowOffset,
                                                     dy: -shadowOffset), cornerRadius: radius)
        shadow.fillColor = currentTheme == .classic ? boardColor(0x3a2a1b, alpha: 0.33)
            : boardColor(currentTheme == .paperMap ? 0x1f150d : 0x141012)
        shadow.strokeColor = .clear
        boardLayer.addChild(shadow)

        let surface = SKShapeNode(rect: panel, cornerRadius: radius)
        surface.fillColor = boardColor(fill)
        surface.strokeColor = .clear
        surface.zPosition = 1
        boardLayer.addChild(surface)

        if currentTheme == .pixel || currentTheme == .paperMap {
            drawSurfaceTexture(in: panel.insetBy(dx: rimWidth / 2, dy: rimWidth / 2), radius: radius)
        } else if currentTheme == .nulltale {
            drawDungeonTiles(in: grid)
            if let texture = AssetLoader.texture(named: "border_copper", ext: "png", subdirectory: "Assets/nulltale") {
                texture.filteringMode = .nearest
                let border = SKSpriteNode(texture: texture, size: panel.size)
                border.centerRect = CGRect(x: 10.0 / 32, y: 10.0 / 32, width: 12.0 / 32, height: 12.0 / 32)
                border.position = CGPoint(x: panel.midX, y: panel.midY)
                border.zPosition = 5
                boardLayer.addChild(border)
                return
            }
        }

        let outline = SKShapeNode(rect: panel, cornerRadius: radius)
        outline.strokeColor = boardColor(rim)
        outline.lineWidth = rimWidth
        outline.zPosition = 5
        boardLayer.addChild(outline)
    }

    private func drawSurfaceTexture(in panel: CGRect, radius: CGFloat) {
        let stone = currentTheme == .pixel
        let name = stone ? "pixel-board" : "map-board"
        let directory = stone ? "Assets/pixel" : "Assets/paper-map"
        guard let texture = AssetLoader.texture(named: name, ext: "jpg", subdirectory: directory) else { return }
        texture.filteringMode = .nearest
        let crop = SKCropNode()
        let mask = SKShapeNode(rect: panel, cornerRadius: radius)
        mask.fillColor = .white
        mask.strokeColor = .clear
        crop.maskNode = mask
        crop.zPosition = 2

        let material = SKSpriteNode(texture: texture)
        let textureSize = texture.size()
        let scale = max(panel.width / textureSize.width, panel.height / textureSize.height)
        material.size = CGSize(width: textureSize.width * scale, height: textureSize.height * scale)
        material.position = CGPoint(x: panel.midX, y: panel.midY)
        crop.addChild(material)

        let tint = SKShapeNode(rect: panel)
        tint.fillColor = stone ? boardColor(0x161814, alpha: 0.29) : boardColor(0xe9d9b7, alpha: 0.17)
        tint.strokeColor = .clear
        tint.zPosition = 1
        crop.addChild(tint)
        boardLayer.addChild(crop)

        let inset = cellSize * 0.036
        let lip = SKShapeNode(rect: panel.insetBy(dx: inset, dy: inset), cornerRadius: radius)
        lip.strokeColor = stone ? UIColor.white.withAlphaComponent(0.14) : boardColor(0x5c3e24, alpha: 0.35)
        lip.lineWidth = inset
        lip.zPosition = 3
        boardLayer.addChild(lip)
    }

    private func drawDungeonTiles(in grid: CGRect) {
        let light = CGMutablePath()
        let dark = CGMutablePath()
        let inset = cellSize / 30
        for row in 0..<9 where row != 4 {
            for column in 0..<8 {
                let tile = CGRect(x: grid.minX + CGFloat(column) * cellSize,
                                  y: grid.minY + CGFloat(row) * cellSize,
                                  width: cellSize, height: cellSize).insetBy(dx: inset, dy: inset)
                let path = (row + column).isMultiple(of: 2) ? light : dark
                path.addRect(tile)
            }
        }
        let river = CGPath(rect: CGRect(x: grid.minX - cellSize * 0.10, y: grid.midY - cellSize / 2,
                                       width: grid.width + cellSize * 0.20, height: cellSize), transform: nil)
        for (path, color) in [(light as CGPath, boardColor(0x3a222d, alpha: 0.45)),
                              (dark as CGPath, boardColor(0x252d38, alpha: 0.45)),
                              (river, boardColor(0x18121a, alpha: 0.72))] {
            let node = SKShapeNode(path: path)
            node.fillColor = color
            node.strokeColor = .clear
            node.zPosition = 2
            boardLayer.addChild(node)
        }
    }

    private func drawGrid(in grid: CGRect) {
        let lines = CGMutablePath()
        func line(_ path: CGMutablePath, from x: CGFloat, _ y: CGFloat, to endX: CGFloat, _ endY: CGFloat) {
            path.move(to: CGPoint(x: grid.minX + x * cellSize, y: grid.minY + y * cellSize))
            path.addLine(to: CGPoint(x: grid.minX + endX * cellSize, y: grid.minY + endY * cellSize))
        }
        for row in 0...9 {
            let y = CGFloat(row)
            line(lines, from: 0, y, to: 8, y)
        }
        for column in 0...8 {
            let x = CGFloat(column)
            if column == 0 || column == 8 {
                line(lines, from: x, 0, to: x, 9)
            } else {
                line(lines, from: x, 0, to: x, 4)
                line(lines, from: x, 5, to: x, 9)
            }
        }
        for y: CGFloat in [0, 7] {
            line(lines, from: 3, y, to: 5, y + 2)
            line(lines, from: 5, y, to: 3, y + 2)
        }

        let markers = CGMutablePath()
        let markedSquares = [(2, 1), (2, 7), (7, 1), (7, 7)] +
            [3, 6].flatMap { row in [0, 2, 4, 6, 8].map { (row, $0) } }
        let gap = cellSize * 5 / 60
        let arm = cellSize * 9 / 60
        for (row, column) in markedSquares {
            let point = pointFor(r: row, c: column)
            let isLeftEdge = column == (isFlipped ? 8 : 0)
            let isRightEdge = column == (isFlipped ? 0 : 8)
            for dx: CGFloat in [-1, 1] where (dx < 0 && !isLeftEdge) || (dx > 0 && !isRightEdge) {
                for dy: CGFloat in [-1, 1] {
                    let corner = CGPoint(x: point.x + dx * gap, y: point.y + dy * gap)
                    markers.move(to: CGPoint(x: corner.x + dx * arm, y: corner.y))
                    markers.addLine(to: corner)
                    markers.addLine(to: CGPoint(x: corner.x, y: corner.y + dy * arm))
                }
            }
        }

        let frame = CGPath(rect: grid.insetBy(dx: -cellSize * 0.10, dy: -cellSize * 0.10), transform: nil)
        for (path, width) in [(lines as CGPath, 1.6), (markers as CGPath, 1.3), (frame, 2.5)] {
            if currentTheme == .pixel {
                let cut = SKShapeNode(path: path)
                cut.strokeColor = boardColor(0x1f1d18, alpha: 0.82)
                cut.lineWidth = cellSize * width / 60
                cut.position = CGPoint(x: cellSize * 1.4 / 60, y: -cellSize * 1.4 / 60)
                cut.zPosition = 6
                boardLayer.addChild(cut)
            }
            let stroke = SKShapeNode(path: path)
            stroke.strokeColor = boardColor(boardInk, alpha: currentTheme == .pixel ? 0.88 : 1)
            stroke.lineWidth = cellSize * width / 60
            stroke.zPosition = 7
            boardLayer.addChild(stroke)
        }
    }

    private func drawBoardLabels(in grid: CGRect) {
        let coordinateInk: UInt32
        let coordinateShadow: UInt32?
        switch currentTheme {
        case .classic: (coordinateInk, coordinateShadow) = (0x5c3d19, nil)
        case .woodGrain: (coordinateInk, coordinateShadow) = (0xfff4da, 0x35231a)
        case .pixel: (coordinateInk, coordinateShadow) = (0xf5ebd6, 0x1c1f1a)
        case .paperMap: (coordinateInk, coordinateShadow) = (0x3b2616, 0xfff5e0)
        case .nulltale: (coordinateInk, coordinateShadow) = (0xf4d8ba, 0x120d14)
        }

        func label(_ text: String, at point: CGPoint, font: UIFont, color: UInt32, outline: UInt32? = nil) {
            let node = SKLabelNode(text: text)
            node.fontName = font.fontName
            node.fontSize = font.pointSize
            node.fontColor = boardColor(color)
            node.verticalAlignmentMode = .center
            node.position = point
            node.zPosition = 9
            boardLayer.addChild(node)
            if let outline {
                let shadow = SKLabelNode(text: text)
                shadow.fontName = font.fontName
                shadow.fontSize = font.pointSize
                shadow.fontColor = boardColor(outline)
                shadow.verticalAlignmentMode = .center
                shadow.position = CGPoint(x: point.x + 0.55, y: point.y - 0.65)
                shadow.zPosition = 8
                boardLayer.addChild(shadow)
            }
        }

        let river: [String] = currentPieceStyle == .vi ? ["SỞ HÀ", "HÁN GIỚI"] :
            ["楚 河", currentPieceStyle == .hanSimp ? "汉 界" : "漢 界"]
        let riverSize = cellSize * (currentPieceStyle == .vi ? 0.30 : 0.40)
        let riverFont = currentPieceStyle == .vi ? UIFont.boldSystemFont(ofSize: riverSize) :
            UIFont(name: "KaitiTC-Bold", size: riverSize) ?? UIFont.boldSystemFont(ofSize: riverSize)
        for (index, text) in river.enumerated() {
            let point = CGPoint(x: grid.minX + cellSize * CGFloat(2 + index * 4), y: grid.midY)
            let art = index == 0 ? "grain-river-left" : "grain-river-right"
            if currentTheme == .woodGrain, currentPieceStyle != .vi,
               let texture = WoodGrainArt.texture(art) {
                let sprite = SKSpriteNode(texture: texture)
                sprite.size = CGSize(width: cellSize * 1.48, height: cellSize * 1.48 * texture.size().height / texture.size().width)
                sprite.position = point
                sprite.zPosition = 9
                boardLayer.addChild(sprite)
            } else {
                label(text, at: point, font: riverFont, color: boardInk)
            }
        }

        let numberFont = UIFont.boldSystemFont(ofSize: cellSize * 0.24)
        let numberInset = cellSize * (currentTheme == .woodGrain ? 0.81 : 0.60)
        for column in 0..<XiangqiEngine.cols {
            let x = grid.minX + CGFloat(column) * cellSize
            let topNumber = column + 1
            let bottomNumber = XiangqiEngine.cols - column
            label(String(topNumber), at: CGPoint(x: x, y: grid.maxY + numberInset),
                  font: numberFont, color: coordinateInk, outline: coordinateShadow)
            label(String(bottomNumber), at: CGPoint(x: x, y: grid.minY - numberInset),
                  font: numberFont, color: coordinateInk, outline: coordinateShadow)
        }
    }

    // MARK: - Pieces
    private var liftedElevation: CGFloat { reduceMotion ? 0.22 : 1 }

    private func rebuildPieces() {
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
                if node.isSelected, !reduceMotion { node.woodArt?.show(.lift) }
                piecesLayer.addChild(node)
                pieceNodes[square] = node
            }
        }
    }

    private func animateOpeningIfNeeded() {
        guard currentTheme == .woodGrain, !reduceMotion, lastMove == nil,
              currentBoard == XiangqiEngine.createInitialBoard() else { return }

        let fileOrder = [4, 3, 5, 2, 6, 1, 7, 0, 8]
        let fileRank = Dictionary(uniqueKeysWithValues: fileOrder.enumerated().map { ($1, $0) })
        let squares = pieceNodes.keys.sorted { lhs, rhs in
            let leftFile = fileRank[lhs.c] ?? lhs.c
            let rightFile = fileRank[rhs.c] ?? rhs.c
            if leftFile != rightFile { return leftFile < rightFile }
            let leftRow = abs(lhs.r * 2 - 9)
            let rightRow = abs(rhs.r * 2 - 9)
            if leftRow != rightRow { return leftRow < rightRow }
            return lhs.r < rhs.r
        }

        let requestID = UUID()
        openingAnimationRequestID = requestID
        pendingOpeningSquares = squares
        WoodGrainArt.preloadRevealTextures { [weak self] in
            guard let self,
                  self.openingAnimationRequestID == requestID,
                  self.currentTheme == .woodGrain,
                  !self.reduceMotion,
                  self.lastMove == nil,
                  self.selectedSquare == nil,
                  self.currentBoard == XiangqiEngine.createInitialBoard() else { return }
            self.openingAnimationRequestID = nil
            self.playOpeningReveal(self.pendingOpeningSquares)
        }
    }

    private func playOpeningReveal(_ squares: [BoardSquare]) {
        for (index, square) in squares.enumerated() {
            guard let art = pieceNodes[square]?.woodArt else { continue }
            let isRed = art.side == .red
            let sideOffset: TimeInterval = isRed ? 0.012 : 0
            art.show(isRed ? .revealRed : .revealBlack, animated: true,
                     delay: TimeInterval(index) * 0.010 + sideOffset)
        }
    }

    private func setElevation(_ elevation: CGFloat, on node: PieceNode) {
        node.elevation = elevation
        if node.woodArt == nil {
            node.face.position.y = cellSize * 0.15 * elevation
            node.face.setScale(1 + 0.085 * elevation)
        }
        node.shadow.position = CGPoint(x: cellSize * (0.025 + 0.10 * elevation),
                                       y: -cellSize * (0.065 + 0.11 * elevation))
        node.shadow.size = CGSize(width: cellSize * (0.99 + 0.20 * elevation),
                                  height: cellSize * (0.93 + 0.06 * elevation))
        let restingShadowAlpha: CGFloat = currentTheme == .paperMap || currentTheme == .pixel ? 0.46 : 0.37
        node.shadow.alpha = restingShadowAlpha + 0.13 * elevation
    }

    private func movePiece(_ piece: PieceNode, to layer: SKNode, zPosition: CGFloat) {
        if piece.parent !== layer {
            let scenePosition = piece.parent?.convert(piece.position, to: self) ?? piece.position
            piece.removeFromParent()
            layer.addChild(piece)
            piece.position = layer.convert(scenePosition, from: self)
        }
        piece.zPosition = zPosition
    }

    private func elevationAction(for node: PieceNode, from start: CGFloat, to target: CGFloat, duration: TimeInterval) -> SKAction {
        let action = SKAction.customAction(withDuration: duration) { [weak self] sprite, elapsed in
            guard let self, let piece = sprite as? PieceNode else { return }
            let t = min(1, elapsed / CGFloat(duration))
            self.setElevation(start + (target - start) * t * t * (3 - 2 * t), on: piece)
        }
        return .sequence([action, .run { [weak self, weak node] in
            if let node { self?.setElevation(target, on: node) }
        }])
    }

    private func landing(
        for node: PieceNode,
        from elevation: CGFloat,
        isCapture: Bool = false,
        isCheck: Bool = false,
        onContact: (() -> Void)? = nil
    ) -> SKAction {
        if let art = node.woodArt {
            let animate = !reduceMotion
            let pose: WoodGrainArt.Pose = isCapture ? .capture : .land
            return .sequence([
                .run { [weak self, weak node, weak art] in
                    guard let self, let node else { return }
                    art?.show(animate ? pose : .rest, animated: animate)
                    let shadow = self.elevationAction(for: node, from: node.elevation, to: 0,
                                                      duration: animate ? 0.10 : 0.075)
                    node.run(shadow, withKey: "wood-shadow")
                    onContact?()
                },
                .wait(forDuration: animate ? pose.duration : 0.075)
            ])
        }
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

    private func updateSelection() {
        for (square, node) in pieceNodes {
            let selected = square == selectedSquare
            guard node !== movingPiece, selected != node.isSelected else { continue }
            node.isSelected = selected
            node.removeAction(forKey: "pose")
            node.removeAction(forKey: "wood-shadow")
            if selected {
                if !reduceMotion { node.woodArt?.show(.lift, animated: true) }
                node.zPosition = PieceZOrder.selected
                node.run(elevationAction(for: node, from: node.elevation, to: liftedElevation,
                                         duration: reduceMotion ? 0.08 : 0.16), withKey: "pose")
            } else {
                let duration: TimeInterval = reduceMotion ? 0.06 : 0.11
                node.woodArt?.settleAfterDeselection(duration: duration)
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

    private func reportMoveContact(_ id: UUID) {
        DispatchQueue.main.async { [weak self] in self?.onMoveContact?(id) }
    }

    private func reportUndoMoveContact(_ id: UUID) {
        DispatchQueue.main.async { [weak self] in self?.onUndoMoveContact?(id) }
    }

    private func moveTravelDuration(distance: Double, mover: PieceNode) -> TimeInterval {
        if reduceMotion { return 0.12 }
        if mover.woodArt != nil { return min(0.33, 0.115 + 0.075 * sqrt(distance)) }
        return min(0.36, 0.22 + 0.022 * distance)
    }

    private func travelProgress(_ time: CGFloat) -> CGFloat {
        let t = min(max(time, 0), 1)
        return t * t * t * (t * (t * 6 - 15) + 10)
    }

    private func travelAction(to target: CGPoint, duration: TimeInterval, mover: PieceNode) -> SKAction {
        if let art = mover.woodArt, !reduceMotion {
            let origin = mover.position
            let delta = CGVector(dx: target.x - origin.x, dy: target.y - origin.y)
            let initialHeight = art.liftHeight
            let startingScale = CGSize(width: art.xScale, height: art.yScale)
            let initialElevation = mover.elevation
            if art.pose == .lift {
                art.prepareForTravel()
            } else {
                art.show(.lift, animated: true, drivesHandling: false)
            }
            return .customAction(withDuration: duration) { [weak self, weak art] sprite, elapsed in
                guard let self, let piece = sprite as? PieceNode, let art else { return }
                let time = min(1, elapsed / duration)
                let progress = self.travelProgress(time)
                piece.position = CGPoint(x: origin.x + delta.dx * progress, y: origin.y + delta.dy * progress)
                let arc = 0.14 * sin(.pi * progress)
                let height = initialHeight * (1 - progress) + arc
                art.updateTravel(height: height, progress: progress, startingScale: startingScale)
                let elevation = initialElevation * (1 - progress) + arc / 0.18
                self.setElevation(min(1, elevation), on: piece)
            }
        }

        let slide = SKAction.move(to: target, duration: duration)
        slide.timingMode = .easeInEaseOut
        let lift = elevationAction(for: mover, from: mover.elevation, to: liftedElevation,
                                   duration: min(reduceMotion ? 0.08 : 0.14, duration))
        return .group([slide, lift])
    }

    private func animateUndo(
        _ move: Move,
        mover: PieceNode,
        restoredPiece: Piece?,
        audioID: UUID?
    ) {
        awaitingMoveContact = true
        if currentTheme == .woodGrain { rebuildMoveTrail() }
        let source = BoardSquare(r: move.fromR, c: move.fromC)
        let destination = BoardSquare(r: move.toR, c: move.toC)

        if let previous = movingPiece,
           let square = pieceNodes.first(where: { $0.value === previous })?.key {
            previous.removeAction(forKey: "flight")
            previous.position = pointFor(r: square.r, c: square.c)
            movePiece(previous, to: piecesLayer, zPosition: PieceZOrder.resting)
            setElevation(0, on: previous)
            previous.woodArt?.show(.rest)
        }
        capturedPiece?.removeFromParent()
        capturedPiece = nil

        pieceNodes.removeValue(forKey: source)
        pieceNodes[source] = mover
        movingPiece = mover
        mover.removeAllActions()
        mover.isSelected = false
        movePiece(mover, to: movingPiecesLayer, zPosition: PieceZOrder.moving)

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
        } else {
            pieceNodes.removeValue(forKey: destination)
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
                self.awaitingMoveContact = false
                if self.currentTheme == .woodGrain { self.rebuildMoveTrail() }
                self.rebuildHints()
            },
            landing(for: mover, from: liftedElevation, onContact: { [weak self] in
                guard let self, let audioID else { return }
                self.reportUndoMoveContact(audioID)
            }),
            .run { [weak self, weak mover] in
                guard let self, let mover else { return }
                self.movePiece(mover, to: self.piecesLayer, zPosition: PieceZOrder.resting)
                self.movingPiece = nil
                self.updateSelection()
                self.updatePieceOutlines()
            }
        ]), withKey: "flight")
    }

    private func animateMove(_ move: Move, mover: PieceNode, audioID: UUID?, isCheck: Bool) {
        awaitingMoveContact = true
        if currentTheme == .woodGrain { rebuildMoveTrail() }
        let source = BoardSquare(r: move.fromR, c: move.fromC)
        let destination = BoardSquare(r: move.toR, c: move.toC)

        // A newer board update can arrive while the previous piece is still in flight.
        if let previous = movingPiece,
           let square = pieceNodes.first(where: { $0.value === previous })?.key {
            previous.removeAction(forKey: "flight")
            previous.position = pointFor(r: square.r, c: square.c)
            movePiece(previous, to: piecesLayer, zPosition: PieceZOrder.resting)
            setElevation(0, on: previous)
            previous.woodArt?.show(.rest)
        }
        capturedPiece?.removeFromParent()
        capturedPiece = pieceNodes.removeValue(forKey: destination)
        capturedPiece?.removeAllActions()
        capturedPiece?.outline?.removeFromParent()
        if let capturedPiece {
            capturedPiece.zPosition = PieceZOrder.captured
            setElevation(0, on: capturedPiece)
            capturedPiece.woodArt?.show(.rest)
        }

        pieceNodes.removeValue(forKey: source)
        pieceNodes[destination] = mover
        movingPiece = mover
        mover.removeAllActions()
        mover.isSelected = false
        movePiece(mover, to: movingPiecesLayer, zPosition: PieceZOrder.moving)

        let isCapture = capturedPiece != nil
        let target = pointFor(r: destination.r, c: destination.c)
        let distance = Double(hypot(target.x - mover.position.x, target.y - mover.position.y) / cellSize)
        let baseTravel = moveTravelDuration(distance: distance, mover: mover)
        let checkSpeedFactor = reduceMotion ? 0.86 : (mover.woodArt == nil ? 0.74 : 0.92)
        let travel = isCheck ? baseTravel * checkSpeedFactor : baseTravel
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
                self.movingPiece = nil
                self.updateSelection()
                self.updatePieceOutlines()
            }
        ]), withKey: "flight")
    }

    private func makePieceNode(piece: Piece, radius: CGFloat) -> PieceNode {
        let node = PieceNode(shadowTexture: shadowTexture)
        let container = node.face
        let isRed = piece.side == .red

        switch currentTheme {
        case .nulltale:
            // Square RPG tiles (frame_plum / frame_steel)

            let texName = isRed ? "frame_plum" : "frame_steel"
            if let tex = AssetLoader.texture(named: texName, ext: "png", subdirectory: "Assets/nulltale") {
                tex.filteringMode = .nearest
                let sprite = SKSpriteNode(texture: tex)
                sprite.size = CGSize(width: radius * 1.95, height: radius * 1.95)
                container.addChild(sprite)
            }
            addGlyph(
                to: container,
                piece: piece,
                radius: radius * 0.88,
                textColor: isRed ? UIColor(red: 1.0, green: 0.91, blue: 0.78, alpha: 1) : UIColor(red: 0.09, green: 0.13, blue: 0.16, alpha: 1),
                yOffset: 0
            )

        case .pixel, .paperMap:
            // Textured circular pixel / parchment stones

            let texName: String
            let rimColor: UIColor
            let baseColor: UIColor
            let txtColor: UIColor
            if currentTheme == .pixel {
                texName = isRed ? "pixel-piece-red" : "pixel-piece-blue"
                baseColor = boardColor(isRed ? 0x26221b : 0x0f172a)
                rimColor = boardColor(isRed ? 0x3f382e : 0x1e293b)
                txtColor = boardColor(isRed ? 0x991b1b : 0x0f172a)
            } else {
                texName = isRed ? "map-piece-red" : "map-piece-blue"
                rimColor = boardColor(isRed ? 0x6b241c : 0x213840)
                baseColor = boardColor(isRed ? 0x3f1610 : 0x14242a)
                txtColor = boardColor(isRed ? 0x8f1d1d : 0x1c2e33)
            }

            if let tex = texturedDiscTexture(named: texName, rimColor: rimColor, baseColor: baseColor) {
                let disc = SKSpriteNode(texture: tex)
                disc.size = CGSize(width: radius * 2.12, height: radius * 2.12)
                // Center the face on the square while the base extends below it.
                disc.position.y = -disc.size.height * 3 / 128
                container.addChild(disc)
            }

            addGlyph(to: container, piece: piece, radius: radius * 0.92, textColor: txtColor, yOffset: 0)

        case .woodGrain:
            var customLettering: SKNode?
            if currentPieceStyle != .woodGrain {
                let lettering = SKNode()
                // Resting Spine keyframes scale the face, so compensate before animating it.
                addGlyph(to: lettering, piece: piece, radius: radius * 1.10,
                         textColor: WoodGrainArt.inkColor(for: piece.side), yOffset: 0)
                customLettering = lettering
            }
            let art = WoodGrainArt.PieceArt(piece: piece, cellSize: cellSize, customLettering: customLettering)
            node.woodArt = art
            container.addChild(art)
        case .classic:
            let disc = SKSpriteNode(texture: isRed ? redDisc : blackDisc)
            disc.size = CGSize(width: radius * 2.14, height: radius * 2.14)
            container.addChild(disc)

            let txtColor = isRed
                ? UIColor(red: 0.60, green: 0.10, blue: 0.11, alpha: 1)
                : UIColor(red: 0.12, green: 0.16, blue: 0.22, alpha: 1)
            addGlyph(to: container, piece: piece, radius: radius * 0.88, textColor: txtColor, yOffset: 0)
        }

        for (index, layer) in container.children.enumerated() {
            layer.zPosition = CGFloat(index) * 0.1
        }
        return node
    }

    private func texturedDiscTexture(named name: String, rimColor: UIColor, baseColor: UIColor) -> SKTexture? {
        if let cached = texturedDiscs[name] { return cached }
        let directory = currentTheme == .pixel ? "Assets/pixel" : "Assets/paper-map"
        guard let source = AssetLoader.uiImage(named: name, ext: "jpg", subdirectory: directory) else { return nil }
        let size = CGSize(width: 128, height: 128)
        let image = UIGraphicsImageRenderer(size: size).image { renderer in
            let ctx = renderer.cgContext
            let inset: CGFloat = 4
            let diameter = size.width - inset * 2
            let circleRect = CGRect(x: inset, y: 1, width: diameter, height: diameter)
            ctx.setFillColor(baseColor.cgColor)
            ctx.fillEllipse(in: circleRect.offsetBy(dx: 0, dy: 7))
            // The artwork overlaps the solid rim, which overlaps the base.
            ctx.setFillColor(rimColor.cgColor)
            ctx.fillEllipse(in: circleRect)
            let artwork = circleRect.insetBy(dx: 4, dy: 4)
            ctx.addEllipse(in: artwork)
            ctx.clip()
            ctx.interpolationQuality = .none
            let zoom = artwork.width * 0.16
            source.draw(in: artwork.insetBy(dx: -zoom, dy: -zoom))
        }
        let tex = SKTexture(image: image)
        texturedDiscs[name] = tex
        return tex
    }

    private func makeDiscTexture(isRed: Bool) -> SKTexture {
        let size = CGSize(width: 128, height: 128)
        let image = UIGraphicsImageRenderer(size: size).image { renderer in
            let context = renderer.cgContext
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            func fill(_ rect: CGRect, from light: UIColor, to dark: UIColor) {
                context.saveGState()
                context.addEllipse(in: rect)
                context.clip()
                let colors = [light.cgColor, dark.cgColor] as CFArray
                let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: nil)!
                context.drawLinearGradient(gradient, start: CGPoint(x: rect.minX, y: rect.minY),
                                           end: CGPoint(x: rect.maxX, y: rect.maxY),
                                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                context.restoreGState()
            }
            let rim = isRed ? UIColor(red: 0.61, green: 0.25, blue: 0.18, alpha: 1)
                            : UIColor(red: 0.25, green: 0.32, blue: 0.32, alpha: 1)
            let bevel = isRed ? UIColor(red: 1, green: 0.87, blue: 0.69, alpha: 1)
                              : UIColor(red: 0.91, green: 0.96, blue: 0.89, alpha: 1)
            fill(CGRect(x: 5, y: 11, width: 118, height: 116), from: rim,
                 to: UIColor(white: 0.16, alpha: 1))
            fill(CGRect(x: 5, y: 4, width: 118, height: 116), from: bevel, to: rim)
            fill(CGRect(x: 10, y: 8, width: 108, height: 108),
                 from: UIColor(red: 1, green: 0.98, blue: 0.91, alpha: 1),
                 to: isRed ? UIColor(red: 0.94, green: 0.76, blue: 0.60, alpha: 1)
                           : UIColor(red: 0.76, green: 0.83, blue: 0.76, alpha: 1))
            context.setStrokeColor(rim.withAlphaComponent(0.45).cgColor)
            context.setLineWidth(1.5)
            context.strokeEllipse(in: CGRect(x: 18, y: 16, width: 92, height: 92))
        }
        return SKTexture(image: image)
    }

    private func lightGlyph(for piece: Piece, color: UIColor) -> SKTexture? {
        if let cached = lightGlyphs[piece.code] { return cached }
        guard let glyph = AssetLoader.uiImage(named: piece.code, ext: "png", subdirectory: "Assets/calligraphy") else {
            return nil
        }
        let bounds = CGRect(origin: .zero, size: glyph.size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = glyph.scale
        let image = UIGraphicsImageRenderer(size: glyph.size, format: format).image { renderer in
            glyph.draw(in: bounds)
            renderer.cgContext.setBlendMode(.sourceIn)
            renderer.cgContext.setFillColor(color.cgColor)
            renderer.cgContext.fill(bounds)
        }
        let texture = SKTexture(image: image)
        lightGlyphs[piece.code] = texture
        return texture
    }

    private func thaoThuGlyph(for piece: Piece, yOffset: CGFloat) -> SKSpriteNode? {
        let scale = (view?.contentScaleFactor ?? 2) * 2
        if thaoThuCacheStyle?.theme != currentTheme || thaoThuCacheStyle?.cellSize != cellSize ||
            thaoThuCacheStyle?.scale != scale {
            thaoThuTextures.removeAll()
            thaoThuCacheStyle = (currentTheme, cellSize, scale)
        }

        if let cached = thaoThuTextures[piece.code] {
            let sprite = SKSpriteNode(texture: cached.texture, size: cached.size)
            sprite.position.y = yOffset
            return sprite
        }
        // Match Mobile's board-relative size.
        let fontSize = cellSize * 0.57
        let font = CTFontCreateWithName("ZhiMangXing-Regular" as CFString, fontSize, nil)
        guard CTFontCopyPostScriptName(font) as String == "ZhiMangXing-Regular",
              let character = piece.simplifiedChar.utf16.first else { return nil }
        var codeUnit = character
        var glyph = CGGlyph()
        guard CTFontGetGlyphsForCharacters(font, &codeUnit, &glyph, 1),
              let path = CTFontCreatePathForGlyph(font, glyph, nil) else { return nil }

        let isRed = piece.side == .red
        let ink: UInt32
        let shadow: UIColor?
        switch currentTheme {
        case .classic:
            ink = isRed ? 0xb91c1c : 0x1f2937
            shadow = nil
        case .woodGrain:
            ink = isRed ? 0x851f12 : 0x292119
            shadow = nil
        case .pixel:
            ink = isRed ? 0x991b1b : 0x0f172a
            shadow = UIColor.white.withAlphaComponent(isRed ? 0.65 : 0.55)
        case .paperMap:
            ink = isRed ? 0x8f1d1d : 0x1c2e33
            shadow = boardColor(isRed ? 0xfff5e0 : 0xf5eedc).withAlphaComponent(0.75)
        case .nulltale:
            ink = isRed ? 0xffe7c7 : 0x16202a
            shadow = isRed ? boardColor(0x261019) : boardColor(0xebf5ff).withAlphaComponent(0.8)
        }

        let bounds = path.boundingBoxOfPath
        let canvas = CGSize(width: bounds.width + fontSize * 0.25, height: bounds.height + fontSize * 0.25)
        let isRedPawn = isRed && piece.type == .pawn
        // The brushwork of 兵 puts its visual weight below and right of its bounds' center.
        let opticalX = isRedPawn ? -fontSize * 0.025 : 0
        let opticalY = isRedPawn ? fontSize * 0.068 : 0
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let image = UIGraphicsImageRenderer(size: canvas, format: format).image { renderer in
            let context = renderer.cgContext
            context.translateBy(x: canvas.width / 2 + opticalX, y: canvas.height / 2 - opticalY)
            context.scaleBy(x: 1, y: -1)
            context.translateBy(x: -bounds.midX, y: -bounds.midY)

            if let shadow {
                context.saveGState()
                let shiftsRight = currentTheme == .pixel || (currentTheme == .nulltale && isRed)
                context.translateBy(x: shiftsRight ? 1 : 0, y: -1)
                context.setFillColor(shadow.cgColor)
                context.addPath(path)
                context.fillPath()
                context.restoreGState()
            }

            context.setFillColor(boardColor(ink).cgColor)
            context.addPath(path)
            context.fillPath()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        thaoThuTextures[piece.code] = (texture, image.size)
        let sprite = SKSpriteNode(texture: texture, size: image.size)
        sprite.position.y = yOffset
        return sprite
    }

    private func addGlyph(to container: SKNode, piece: Piece, radius pieceRadius: CGFloat, textColor: UIColor, yOffset: CGFloat) {
        let radius = pieceRadius * 0.92
        if currentPieceStyle == .woodGrain, let texture = WoodGrainArt.letteringTexture(for: piece) {
            let sprite = SKSpriteNode(texture: texture, size: CGSize(width: radius * 1.9, height: radius * 1.824))
            sprite.position.y = yOffset
            sprite.color = textColor
            sprite.colorBlendFactor = 1
            container.addChild(sprite)
            return
        }

        if currentPieceStyle == .calligraphy {
            let needsLightInk = currentTheme == .nulltale && piece.side == .red
            let texture = needsLightInk ? lightGlyph(for: piece, color: textColor) :
                AssetLoader.texture(named: piece.code, ext: "png", subdirectory: "Assets/calligraphy")
            if let texture {
                let sprite = SKSpriteNode(texture: texture)
                sprite.size = CGSize(width: radius * 1.75, height: radius * 1.75)
                sprite.position = CGPoint(x: 0, y: yOffset)
                if currentTheme == .classic {
                    sprite.color = textColor
                    sprite.colorBlendFactor = 0.85
                }
                container.addChild(sprite)
                return
            }
        }

        switch currentPieceStyle {
        case .vi:
            let lbl = SKLabelNode(text: piece.vietnameseName)
            lbl.fontName = "HelveticaNeue-Bold"
            lbl.fontSize = radius * 0.50
            lbl.fontColor = textColor
            lbl.verticalAlignmentMode = .center
            lbl.position = CGPoint(x: 0, y: yOffset)
            container.addChild(lbl)
        case .both:
            let han = SKLabelNode(text: piece.traditionalChar)
            han.fontName = "PingFangTC-Semibold"
            han.fontSize = radius * 0.78
            han.fontColor = textColor
            han.verticalAlignmentMode = .center
            han.position = CGPoint(x: 0, y: yOffset + radius * 0.16)
            container.addChild(han)

            let vi = SKLabelNode(text: piece.vietnameseName)
            vi.fontName = "HelveticaNeue-Bold"
            vi.fontSize = radius * 0.34
            vi.fontColor = textColor.withAlphaComponent(0.88)
            vi.verticalAlignmentMode = .center
            vi.position = CGPoint(x: 0, y: yOffset - radius * 0.44)
            container.addChild(vi)
        case .hanSimp, .hanSeal:
            if currentPieceStyle == .hanSeal, let glyph = thaoThuGlyph(for: piece, yOffset: yOffset) {
                container.addChild(glyph)
                return
            }

            let lbl = SKLabelNode(text: piece.simplifiedChar)
            lbl.fontName = "PingFangSC-Semibold"
            lbl.fontSize = radius * 1.05
            lbl.fontColor = textColor
            lbl.verticalAlignmentMode = .center
            lbl.position = CGPoint(x: 0, y: yOffset)
            container.addChild(lbl)
        default:
            let lbl = SKLabelNode(text: piece.traditionalChar)
            lbl.fontName = "PingFangTC-Semibold"
            lbl.fontSize = radius * 1.05
            lbl.fontColor = textColor
            lbl.verticalAlignmentMode = .center
            lbl.position = CGPoint(x: 0, y: yOffset)
            container.addChild(lbl)
        }
    }

    // MARK: - Hints & Indicators
    private func rebuildHints() {
        hintsLayer.removeAllChildren()
        captureHintsLayer.removeAllChildren()
        checkAura?.removeFromParent()
        checkAura = nil

        updatePieceOutlines()

        if let cm = coachMove {
            let fromPt = pointFor(r: cm.fromR, c: cm.fromC)
            let toPt = pointFor(r: cm.toR, c: cm.toC)
            let path = CGMutablePath()
            path.move(to: fromPt)
            path.addLine(to: toPt)
            let line = SKShapeNode(path: path)
            line.strokeColor = UIColor.systemCyan.withAlphaComponent(0.85)
            line.lineWidth = 4.0
            line.lineCap = .round
            hintsLayer.addChild(line)

            let target = SKShapeNode(circleOfRadius: cellSize * 0.45)
            target.strokeColor = UIColor.systemCyan
            target.fillColor = UIColor.systemCyan.withAlphaComponent(0.22)
            target.lineWidth = 2.5
            target.position = toPt
            if !reduceMotion {
                target.run(SKAction.repeatForever(SKAction.sequence([
                    SKAction.scale(to: 1.12, duration: 0.5),
                    SKAction.scale(to: 0.95, duration: 0.5)
                ])))
            }
            hintsLayer.addChild(target)
        }

        for move in legalMoves {
            let point = pointFor(r: move.toR, c: move.toC)
            if currentBoard[move.toR][move.toC] == nil {
                drawLegalDestination(at: point)
            } else {
                drawCaptureTarget(at: point)
            }
        }

        if !awaitingMoveContact, let checkSide = inCheckSide,
           let kingSq = XiangqiEngine.findKing(currentBoard, side: checkSide),
           let king = pieceNodes[BoardSquare(r: kingSq.r, c: kingSq.c)] {
            let aura: SKNode
            if currentTheme == .woodGrain,
               let ring = woodGrainRing(scale: 1.15, tint: boardColor(0xc73522)) {
                let effect = SKNode()
                if let texture = WoodGrainArt.texture("grain-check-glow") {
                    let size = cellSize * 1.26
                    let glow = SKSpriteNode(texture: texture, size: CGSize(width: size, height: size))
                    glow.color = boardColor(0xff4930)
                    glow.colorBlendFactor = 1
                    glow.alpha = 0.25
                    effect.addChild(glow)
                }
                ring.zPosition = 1
                effect.addChild(ring)
                aura = effect
            } else {
                let radius = cellSize * (currentTheme == .nulltale ? 0.50 : 0.53)
                let ring = pieceOutline(radius: radius)
                ring.strokeColor = UIColor.systemRed
                ring.fillColor = UIColor.systemRed.withAlphaComponent(0.22)
                ring.lineWidth = cellSize * 0.07
                aura = ring
            }
            aura.zPosition = currentTheme == .woodGrain ? 3 : 20
            if !reduceMotion {
                aura.run(SKAction.repeatForever(SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.35, duration: 0.35),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.35)
                ])))
            }
            if currentTheme == .woodGrain {
                aura.position = pointFor(r: kingSq.r, c: kingSq.c)
                pieceIndicatorsLayer.addChild(aura)
            } else {
                king.face.addChild(aura)
            }
            checkAura = aura
        }
    }

    private func updatePieceOutlines() {
        let showLastMove = currentTheme != .woodGrain || !awaitingMoveContact
        let lastDestination = showLastMove ? lastMove.map { BoardSquare(r: $0.toR, c: $0.toC) } : nil
        for (square, piece) in pieceNodes {
            piece.outline?.removeFromParent()
            piece.outline = nil
            let selected = square == selectedSquare && piece !== movingPiece
            guard selected || square == lastDestination else { continue }

            if currentTheme == .woodGrain {
                let occupant = currentBoard[square.r][square.c]
                if !awaitingMoveContact, occupant?.type == .king, occupant?.side == inCheckSide { continue }
                let lastMoveTint = occupant.map { woodMoveMarkerColor(for: $0.side) }
                if let ring = woodGrainRing(scale: selected ? 1.12 : 1.10,
                                            tint: selected ? boardColor(0xc27a22) : lastMoveTint) {
                    ring.position = pointFor(r: square.r, c: square.c)
                    ring.zPosition = selected ? 2 : 1
                    pieceIndicatorsLayer.addChild(ring)
                    piece.outline = ring
                }
                continue
            }

            let outline = pieceOutline(radius: cellSize * 0.45)
            outline.strokeColor = boardColor(selected ? 0xf59e0b : 0x2563eb)
            outline.lineWidth = cellSize * (selected ? 0.065 : 0.055)
            let usesRaisedDisc = currentTheme == .pixel || currentTheme == .paperMap
            outline.zPosition = usesRaisedDisc || square == lastDestination ? 0.5 : -0.3
            piece.face.addChild(outline)
            piece.outline = outline
        }
    }

    private func woodGrainRing(scale: CGFloat, tint: UIColor?) -> SKSpriteNode? {
        guard let texture = WoodGrainArt.texture("grain-selection") else { return nil }
        let size = cellSize * scale
        let ring = SKSpriteNode(texture: texture, size: CGSize(width: size, height: size))
        if let tint {
            ring.color = tint
            ring.colorBlendFactor = 1
        }
        return ring
    }

    private func woodMoveMarkerColor(for side: Side) -> UIColor {
        side == (isFlipped ? .black : .red) ? .white : boardColor(0x216a83)
    }

    private func pieceOutline(radius: CGFloat) -> SKShapeNode {
        if currentTheme == .nulltale {
            let size = CGSize(width: radius * 2, height: radius * 2)
            return SKShapeNode(rectOf: size, cornerRadius: cellSize * 0.07)
        }
        return SKShapeNode(circleOfRadius: radius)
    }

    private func rebuildMoveTrail() {
        moveTrailLayer.removeAllChildren()
        guard currentTheme != .woodGrain || !awaitingMoveContact else { return }
        if let move = lastMove, let piece = currentBoard[move.toR][move.toC] {
            drawMoveTrail(move, side: piece.side)
        }
    }

    private func drawMoveTrail(_ move: Move, side: Side) {
        let origin = pointFor(r: move.fromR, c: move.fromC)
        let target = pointFor(r: move.toR, c: move.toC)
        guard origin != target else { return }

        if currentTheme == .woodGrain,
           let texture = WoodGrainArt.texture("grain-last-point") {
            let size = cellSize * 0.36
            let point = SKSpriteNode(texture: texture, size: CGSize(width: size, height: size))
            point.position = origin
            point.color = woodMoveMarkerColor(for: side)
            point.colorBlendFactor = 1
            point.zPosition = 1
            moveTrailLayer.addChild(point)
            return
        }

        let unit = cellSize / 60
        let path = CGMutablePath()
        path.move(to: origin)
        path.addLine(to: target)
        let color: UInt32
        let outline: UInt32?
        switch currentTheme {
        case .classic:
            (color, outline) = (side == .red ? 0xf59e0b : 0x38bdf8, nil)
        case .paperMap, .woodGrain:
            (color, outline) = (side == .red ? 0xb91c1c : 0x1e4e5a, 0xf5ebd6)
        case .pixel, .nulltale:
            (color, outline) = (side == .red ? 0xf6c85f : 0x7ad7f0, 0x1b1d17)
        }

        // Render dashed move trail + start ring into a single sprite texture to avoid expensive SKShapeNode path tessellation on long moves
        let pad = cellSize * 0.35
        let bounds = path.boundingBoxOfPath.insetBy(dx: -pad, dy: -pad)
        let texSize = CGSize(width: max(4, ceil(bounds.width)), height: max(4, ceil(bounds.height)))
        let image = UIGraphicsImageRenderer(size: texSize).image { renderer in
            let ctx = renderer.cgContext
            // Flip Y for UIKit coordinate space relative to SpriteKit scene
            ctx.translateBy(x: -bounds.minX, y: bounds.maxY)
            ctx.scaleBy(x: 1, y: -1)

            let dashLengths: [CGFloat] = [9, 5, 4, 6, 11, 4, 6, 5].map { $0 * unit }
            ctx.saveGState()
            ctx.setLineDash(phase: 0, lengths: dashLengths)
            if let outline {
                ctx.addPath(path)
                ctx.setStrokeColor(boardColor(outline, alpha: 0.88).cgColor)
                ctx.setLineWidth(5.5 * unit)
                ctx.setLineCap(.butt)
                ctx.strokePath()
            }
            ctx.addPath(path)
            ctx.setStrokeColor(boardColor(color, alpha: outline == nil ? 0.88 : 0.96).cgColor)
            ctx.setLineWidth((outline == nil ? 2.8 : 3.0) * unit)
            ctx.setLineCap(outline == nil ? .round : .butt)
            ctx.strokePath()
            ctx.restoreGState()

            let ringR = cellSize * 0.144
            let ringRect = CGRect(x: origin.x - ringR, y: origin.y - ringR, width: ringR * 2, height: ringR * 2)
            ctx.setFillColor(boardColor(0x2563eb, alpha: 0.20).cgColor)
            ctx.fillEllipse(in: ringRect)
            ctx.setStrokeColor(boardColor(0x2563eb, alpha: 0.75).cgColor)
            ctx.setLineWidth(2 * unit)
            ctx.strokeEllipse(in: ringRect)

            if outline == nil {
                let dotR = 4.5 * unit
                let dotRect = CGRect(x: origin.x - dotR, y: origin.y - dotR, width: dotR * 2, height: dotR * 2)
                ctx.setFillColor(boardColor(color, alpha: 0.78).cgColor)
                ctx.fillEllipse(in: dotRect)
            } else {
                let box = 8 * unit
                let boxRect = CGRect(x: origin.x - box / 2, y: origin.y - box / 2, width: box, height: box)
                ctx.setFillColor(boardColor(color, alpha: 1.0).cgColor)
                ctx.fill(boxRect)
                ctx.setStrokeColor(boardColor(outline!).cgColor)
                ctx.setLineWidth(2 * unit)
                ctx.stroke(boxRect)
            }
        }
        let sprite = SKSpriteNode(texture: SKTexture(image: image), size: texSize)
        sprite.position = CGPoint(x: bounds.midX, y: bounds.midY)
        moveTrailLayer.addChild(sprite)
    }

    private func drawLegalDestination(at point: CGPoint) {
        switch currentTheme {
        case .pixel:
            addHintSprite("pixel-move", at: point, scale: 0.495, to: hintsLayer)
        case .nulltale:
            addHintSprite("nulltale-move", at: point, scale: 0.45, to: hintsLayer)
        case .woodGrain:
            guard let texture = WoodGrainArt.texture("grain-move-hint") else { return }
            let marker = SKSpriteNode(texture: texture, size: CGSize(width: cellSize * 0.24, height: cellSize * 0.24))
            marker.position = point
            marker.zPosition = 4
            hintsLayer.addChild(marker)
        case .classic, .paperMap:
            let tex = legalDotTexture()
            let marker = SKSpriteNode(texture: tex, size: tex.size())
            marker.position = point
            marker.zPosition = 4
            hintsLayer.addChild(marker)
        }
    }

    private func legalDotTexture() -> SKTexture {
        if let cached = legalDotCache, cached.theme == currentTheme, abs(cached.cellSize - cellSize) < 0.5 {
            return cached.texture
        }
        let paper = currentTheme == .paperMap
        let radius = cellSize * (paper ? 0.153 : 0.162)
        let strokeW = cellSize * 0.045
        let dim = ceil((radius + strokeW) * 2 + 4)
        let texSize = CGSize(width: dim, height: dim)
        let image = UIGraphicsImageRenderer(size: texSize).image { renderer in
            let ctx = renderer.cgContext
            let rect = CGRect(x: dim / 2 - radius, y: dim / 2 - radius, width: radius * 2, height: radius * 2)
            ctx.setFillColor((paper ? boardColor(0x7d6142) : boardColor(0x16a34a, alpha: 0.78)).cgColor)
            ctx.fillEllipse(in: rect)
            ctx.setStrokeColor(boardColor(paper ? 0x2b1d12 : 0xdcfce7).cgColor)
            ctx.setLineWidth(strokeW)
            ctx.strokeEllipse(in: rect)
            if paper {
                let hlR = cellSize * 0.055
                let hlRect = CGRect(x: dim / 2 - cellSize * 0.04 - hlR, y: dim / 2 - cellSize * 0.04 - hlR, width: hlR * 2, height: hlR * 2)
                ctx.setFillColor(boardColor(0xe6d5b8, alpha: 0.85).cgColor)
                ctx.fillEllipse(in: hlRect)
            }
        }
        let tex = SKTexture(image: image)
        legalDotCache = (currentTheme, cellSize, tex)
        return tex
    }

    private func addHintSprite(_ name: String, at point: CGPoint, scale: CGFloat, to layer: SKNode) {
        guard let texture = AssetLoader.texture(named: name, ext: "png", subdirectory: "Assets/board-hints") else {
            return
        }
        texture.filteringMode = currentTheme == .paperMap ? .linear : .nearest
        let diameter = scale * cellSize
        let marker = SKSpriteNode(texture: texture, size: CGSize(width: diameter, height: diameter))
        marker.position = point
        marker.zPosition = 4
        layer.addChild(marker)
    }

    private func drawCaptureTarget(at point: CGPoint) {
        let theme = currentTheme
        if theme == .classic {
            let radius = cellSize * 0.468
            let circle = CGPath(ellipseIn: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius),
                                transform: nil)
            let tint = SKShapeNode(path: circle)
            tint.position = point
            tint.fillColor = boardColor(0xdc2626, alpha: 0.16)
            tint.strokeColor = .clear
            captureHintsLayer.addChild(tint)
            let dash = circle.copy(dashingWithPhase: 0, lengths: [0.105 * cellSize, 0.07 * cellSize])
            let ring = SKShapeNode(path: dash)
            ring.position = point
            ring.strokeColor = boardColor(0xdc2626)
            ring.lineWidth = cellSize * 0.055
            ring.zPosition = 1
            captureHintsLayer.addChild(ring)
            return
        }

        switch theme {
        case .pixel:
            addHintSprite("pixel-capture", at: point, scale: 0.725, to: captureHintsLayer)
        case .nulltale:
            addHintSprite("nulltale-capture", at: point, scale: 1.026, to: captureHintsLayer)
        case .paperMap:
            addHintSprite("paper-map-capture", at: point, scale: 0.719, to: captureHintsLayer)
        case .woodGrain:
            if let ring = woodGrainRing(scale: 1.12, tint: boardColor(0xc27a22)) {
                ring.position = point
                hintsLayer.addChild(ring)
            }
        case .classic:
            break
        }
    }

    private func ambienceMoteTexture() -> SKTexture {
        if let cached = cachedAmbienceMoteTexture { return cached }
        let baseColor: UIColor = UIColor(red: 0.85, green: 0.45, blue: 0.98, alpha: 1.0)
        let texSize = CGSize(width: 32, height: 32)
        let image = UIGraphicsImageRenderer(size: texSize).image { renderer in
            let colors = [baseColor.withAlphaComponent(0.9).cgColor, baseColor.withAlphaComponent(0).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.15, 1.0])!
            let center = CGPoint(x: texSize.width / 2, y: texSize.height / 2)
            renderer.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: texSize.width / 2, options: [])
        }
        let tex = SKTexture(image: image)
        cachedAmbienceMoteTexture = tex
        return tex
    }

    // MARK: - Ambience
    private func rebuildAmbience() {
        ambienceLayer.removeAllChildren()
        guard !reduceMotion, currentTheme == .nulltale else { return }

        let count = 14
        let moteTex = ambienceMoteTexture()

        for _ in 0..<count {
            let mote = SKSpriteNode(texture: moteTex)
            let diameter = CGFloat.random(in: 8...14)
            mote.size = CGSize(width: diameter, height: diameter)
            mote.alpha = CGFloat.random(in: 0.35...0.75)
            mote.position = CGPoint(
                x: CGFloat.random(in: 0...max(100, size.width)),
                y: CGFloat.random(in: 0...max(100, size.height))
            )
            ambienceLayer.addChild(mote)

            let dx = CGFloat.random(in: -30...30)
            let dy = CGFloat.random(in: 20...55)
            let dur = Double.random(in: 2.4...4.6)
            let drift = SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: dx, y: dy, duration: dur),
                    SKAction.fadeAlpha(to: 0.85, duration: dur * 0.5)
                ]),
                SKAction.group([
                    SKAction.moveBy(x: -dx, y: -dy, duration: dur),
                    SKAction.fadeAlpha(to: 0.15, duration: dur * 0.5)
                ])
            ])
            mote.run(SKAction.repeatForever(drift))
        }
    }
}
