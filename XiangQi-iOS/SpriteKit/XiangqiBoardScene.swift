import SpriteKit
import UIKit

@MainActor
final class XiangqiBoardScene: SKScene {
    var onSquareTapped: ((Int, Int) -> Void)?

    private let ambienceLayer = SKNode()
    private let boardLayer = SKNode()
    private let markersLayer = SKNode()
    private let hintsLayer = SKNode()
    private let piecesLayer = SKNode()
    private let fxLayer = SKNode()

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

    private var pieceNodes: [String: SKNode] = [:]
    private var didSetupLayers = false

    override func didMove(to view: SKView) {
        backgroundColor = .clear
        if !didSetupLayers {
            didSetupLayers = true
            addChild(ambienceLayer)
            addChild(boardLayer)
            addChild(markersLayer)
            addChild(hintsLayer)
            addChild(piecesLayer)
            addChild(fxLayer)
            ambienceLayer.zPosition = 0
            boardLayer.zPosition = 10
            markersLayer.zPosition = 20
            hintsLayer.zPosition = 30
            piecesLayer.zPosition = 40
            fxLayer.zPosition = 50
        }
        recomputeGeometry()
        rebuildBoard()
        rebuildPieces(animatedFrom: nil)
        rebuildHints()
        rebuildAmbience()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard oldSize != size, size.width > 10, size.height > 10 else { return }
        recomputeGeometry()
        rebuildBoard()
        rebuildPieces(animatedFrom: nil)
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
        reduceMotion: Bool
    ) {
        let themeChanged = theme != currentTheme
        let styleChanged = pieceStyle != currentPieceStyle
        let flipChanged = isFlipped != self.isFlipped
        let boardChanged = board != currentBoard
        let prevBoard = currentBoard
        let motionChanged = reduceMotion != self.reduceMotion
        self.reduceMotion = reduceMotion

        currentBoard = board
        currentTheme = theme
        currentPieceStyle = pieceStyle
        self.isFlipped = isFlipped
        self.selectedSquare = selected
        self.legalMoves = legalMoves
        self.lastMove = lastMove
        self.coachMove = coachMove
        self.inCheckSide = inCheckSide

        if themeChanged || flipChanged {
            rebuildBoard()
        }
        if themeChanged || motionChanged {
            rebuildAmbience()
        }
        if motionChanged { fxLayer.removeAllChildren() }
        if boardChanged || themeChanged || styleChanged || flipChanged || motionChanged {
            let animateMove = !reduceMotion && boardChanged && !themeChanged && !styleChanged && !flipChanged
            let animMove = animateMove ? lastMove : nil
            rebuildPieces(animatedFrom: animMove, prevBoard: prevBoard)
        } else {
            updateSelectionScale()
        }
        rebuildHints()
    }

    // MARK: - Geometry
    private func recomputeGeometry() {
        // Fit the outer board, including its 0.74-cell border on each side.
        let availableWidth = max(1, size.width - 8)
        let availableHeight = max(1, size.height - 18)
        cellSize = min(availableWidth / 9.48, availableHeight / 10.48)
        let gridW = cellSize * 8
        let gridH = cellSize * 9
        boardOrigin = CGPoint(
            x: (size.width - gridW) / 2,
            y: (size.height - gridH) / 2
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

    // MARK: - Theme Palette
    private struct ThemePalette {
        let boardBg: UIColor
        let boardBorder: UIColor
        let lineColor: UIColor
        let riverText: UIColor
        let coordText: UIColor
        let cornerRadius: CGFloat
        let textureName: String?
        let textureExt: String?
        let textureSubdir: String?
        let isPixelArt: Bool
    }

    private var palette: ThemePalette {
        switch currentTheme {
        case .classic:
            return ThemePalette(
                boardBg: UIColor(red: 0.87, green: 0.72, blue: 0.48, alpha: 1),
                boardBorder: UIColor(red: 0.36, green: 0.24, blue: 0.10, alpha: 1),
                lineColor: UIColor(red: 0.36, green: 0.24, blue: 0.10, alpha: 0.90),
                riverText: UIColor(red: 0.36, green: 0.24, blue: 0.10, alpha: 0.78),
                coordText: UIColor(red: 0.36, green: 0.24, blue: 0.10, alpha: 0.85),
                cornerRadius: 12,
                textureName: nil, textureExt: nil, textureSubdir: nil, isPixelArt: false
            )
        case .pixel:
            return ThemePalette(
                boardBg: UIColor(red: 0.49, green: 0.54, blue: 0.47, alpha: 1),
                boardBorder: UIColor(red: 0.11, green: 0.11, blue: 0.09, alpha: 1),
                lineColor: UIColor(red: 0.14, green: 0.14, blue: 0.11, alpha: 0.88),
                riverText: UIColor(red: 0.14, green: 0.14, blue: 0.11, alpha: 0.82),
                coordText: UIColor(red: 0.90, green: 0.86, blue: 0.76, alpha: 0.9),
                cornerRadius: 3,
                textureName: "pixel-board", textureExt: "jpg", textureSubdir: "Assets", isPixelArt: true
            )
        case .paperMap:
            return ThemePalette(
                boardBg: UIColor(red: 0.87, green: 0.82, blue: 0.69, alpha: 1),
                boardBorder: UIColor(red: 0.35, green: 0.23, blue: 0.13, alpha: 1),
                lineColor: UIColor(red: 0.23, green: 0.15, blue: 0.09, alpha: 0.88),
                riverText: UIColor(red: 0.23, green: 0.15, blue: 0.09, alpha: 0.78),
                coordText: UIColor(red: 0.23, green: 0.15, blue: 0.09, alpha: 0.88),
                cornerRadius: 3,
                textureName: "map-board", textureExt: "jpg", textureSubdir: "Assets", isPixelArt: true
            )
        case .nulltale:
            return ThemePalette(
                boardBg: UIColor(red: 0.13, green: 0.09, blue: 0.14, alpha: 1),
                boardBorder: UIColor(red: 0.72, green: 0.45, blue: 0.27, alpha: 1),
                lineColor: UIColor(red: 0.83, green: 0.58, blue: 0.37, alpha: 0.82),
                riverText: UIColor(red: 0.96, green: 0.85, blue: 0.73, alpha: 0.85),
                coordText: UIColor(red: 0.96, green: 0.85, blue: 0.73, alpha: 0.88),
                cornerRadius: 2,
                textureName: nil, textureExt: nil, textureSubdir: nil, isPixelArt: true
            )
        case .forest:
            return ThemePalette(
                boardBg: UIColor(red: 0.24, green: 0.33, blue: 0.19, alpha: 1),
                boardBorder: UIColor(red: 0.22, green: 0.15, blue: 0.09, alpha: 1),
                lineColor: UIColor(red: 0.95, green: 0.93, blue: 0.80, alpha: 0.78),
                riverText: UIColor(red: 0.95, green: 0.93, blue: 0.80, alpha: 0.82),
                coordText: UIColor(red: 0.95, green: 0.93, blue: 0.80, alpha: 0.88),
                cornerRadius: 4,
                textureName: nil, textureExt: nil, textureSubdir: nil, isPixelArt: true
            )
        }
    }

    // MARK: - Board Drawing
    private func rebuildBoard() {
        boardLayer.removeAllChildren()
        markersLayer.removeAllChildren()

        let pal = palette
        let gridW = cellSize * 8
        let gridH = cellSize * 9
        let pad = cellSize * 0.74
        let boardRect = CGRect(
            x: boardOrigin.x - pad,
            y: boardOrigin.y - pad,
            width: gridW + pad * 2,
            height: gridH + pad * 2
        )

        if currentTheme == .forest {
            // Render the glade.png clearing behind the grid just like XiangQi-Mobile
            if let gladeTex = AssetLoader.texture(named: "glade", ext: "png", subdirectory: "Assets/forest") {
                gladeTex.filteringMode = .nearest
                let gladeW = gridW * (960.0 / 288.0)
                let gladeH = gladeW * (576.0 / 960.0)
                let gladeSprite = SKSpriteNode(texture: gladeTex)
                gladeSprite.position = CGPoint(x: boardRect.midX, y: boardRect.midY)
                gladeSprite.size = CGSize(width: gladeW, height: gladeH)
                boardLayer.addChild(gladeSprite)
            }
        } else {
            // Drop shadow under board
            let shadow = SKShapeNode(rect: boardRect.offsetBy(dx: 0, dy: -6), cornerRadius: pal.cornerRadius + 2)
            shadow.fillColor = UIColor.black.withAlphaComponent(0.42)
            shadow.strokeColor = .clear
            boardLayer.addChild(shadow)

            // Board base plate
            let bgNode = SKShapeNode(rect: boardRect, cornerRadius: pal.cornerRadius)
            bgNode.fillColor = pal.boardBg
            bgNode.strokeColor = pal.boardBorder
            bgNode.lineWidth = currentTheme == .nulltale ? 5.0 : 3.5
            boardLayer.addChild(bgNode)

            // Textured board overlay
            if let tName = pal.textureName, let tExt = pal.textureExt,
               let tex = AssetLoader.texture(named: tName, ext: tExt, subdirectory: pal.textureSubdir) {
                if pal.isPixelArt { tex.filteringMode = .nearest }
                let crop = SKCropNode()
                let mask = SKShapeNode(rect: boardRect.insetBy(dx: 2, dy: 2), cornerRadius: max(1, pal.cornerRadius - 2))
                mask.fillColor = .white
                crop.maskNode = mask

                let sprite = SKSpriteNode(texture: tex)
                sprite.position = CGPoint(x: boardRect.midX, y: boardRect.midY)
                sprite.size = boardRect.size
                sprite.alpha = 0.85
                crop.addChild(sprite)
                boardLayer.addChild(crop)
            }
        }

        // Outer frame line
        let outerFrame = SKShapeNode(rect: CGRect(x: boardOrigin.x - 4, y: boardOrigin.y - 4, width: gridW + 8, height: gridH + 8))
        outerFrame.strokeColor = pal.lineColor
        outerFrame.lineWidth = 2.2
        boardLayer.addChild(outerFrame)

        // Grid lines
        let gridPath = CGMutablePath()
        for r in 0..<10 {
            let y = boardOrigin.y + CGFloat(r) * cellSize
            gridPath.move(to: CGPoint(x: boardOrigin.x, y: y))
            gridPath.addLine(to: CGPoint(x: boardOrigin.x + gridW, y: y))
        }
        for c in 0..<9 {
            let x = boardOrigin.x + CGFloat(c) * cellSize
            if c == 0 || c == 8 {
                gridPath.move(to: CGPoint(x: x, y: boardOrigin.y))
                gridPath.addLine(to: CGPoint(x: x, y: boardOrigin.y + gridH))
            } else {
                gridPath.move(to: CGPoint(x: x, y: boardOrigin.y))
                gridPath.addLine(to: CGPoint(x: x, y: boardOrigin.y + 4 * cellSize))
                gridPath.move(to: CGPoint(x: x, y: boardOrigin.y + 5 * cellSize))
                gridPath.addLine(to: CGPoint(x: x, y: boardOrigin.y + gridH))
            }
        }
        // Palace diagonals
        let x3 = boardOrigin.x + 3 * cellSize
        let x5 = boardOrigin.x + 5 * cellSize
        gridPath.move(to: CGPoint(x: x3, y: boardOrigin.y))
        gridPath.addLine(to: CGPoint(x: x5, y: boardOrigin.y + 2 * cellSize))
        gridPath.move(to: CGPoint(x: x5, y: boardOrigin.y))
        gridPath.addLine(to: CGPoint(x: x3, y: boardOrigin.y + 2 * cellSize))

        gridPath.move(to: CGPoint(x: x3, y: boardOrigin.y + 7 * cellSize))
        gridPath.addLine(to: CGPoint(x: x5, y: boardOrigin.y + 9 * cellSize))
        gridPath.move(to: CGPoint(x: x5, y: boardOrigin.y + 7 * cellSize))
        gridPath.addLine(to: CGPoint(x: x3, y: boardOrigin.y + 9 * cellSize))

        let gridShape = SKShapeNode(path: gridPath)
        gridShape.strokeColor = pal.lineColor
        gridShape.lineWidth = 1.4
        boardLayer.addChild(gridShape)

        // Cannon & Pawn corner markers
        let markerCoords: [(Int, Int)] = [
            (2, 1), (2, 7), (7, 1), (7, 7),
            (3, 0), (3, 2), (3, 4), (3, 6), (3, 8),
            (6, 0), (6, 2), (6, 4), (6, 6), (6, 8)
        ]
        let mPath = CGMutablePath()
        let gap = cellSize * 0.11
        let arm = cellSize * 0.16
        for (r, c) in markerCoords {
            let pt = pointFor(r: r, c: c)
            if c > 0 {
                for dy: CGFloat in [-1, 1] {
                    mPath.move(to: CGPoint(x: pt.x - gap - arm, y: pt.y + dy * gap))
                    mPath.addLine(to: CGPoint(x: pt.x - gap, y: pt.y + dy * gap))
                    mPath.addLine(to: CGPoint(x: pt.x - gap, y: pt.y + dy * (gap + arm)))
                }
            }
            if c < 8 {
                for dy: CGFloat in [-1, 1] {
                    mPath.move(to: CGPoint(x: pt.x + gap + arm, y: pt.y + dy * gap))
                    mPath.addLine(to: CGPoint(x: pt.x + gap, y: pt.y + dy * gap))
                    mPath.addLine(to: CGPoint(x: pt.x + gap, y: pt.y + dy * (gap + arm)))
                }
            }
        }
        let mShape = SKShapeNode(path: mPath)
        mShape.strokeColor = pal.lineColor
        mShape.lineWidth = 1.2
        boardLayer.addChild(mShape)

        // River text (楚河 漢界)
        let riverY = boardOrigin.y + 4.5 * cellSize
        let leftRiver = SKLabelNode(text: isFlipped ? "漢  界" : "楚  河")
        leftRiver.fontName = "PingFangTC-Semibold"
        leftRiver.fontSize = cellSize * 0.48
        leftRiver.fontColor = pal.riverText
        leftRiver.verticalAlignmentMode = .center
        leftRiver.position = CGPoint(x: boardOrigin.x + 2 * cellSize, y: riverY)
        boardLayer.addChild(leftRiver)

        let rightRiver = SKLabelNode(text: isFlipped ? "楚  河" : "漢  界")
        rightRiver.fontName = "PingFangTC-Semibold"
        rightRiver.fontSize = cellSize * 0.48
        rightRiver.fontColor = pal.riverText
        rightRiver.verticalAlignmentMode = .center
        rightRiver.position = CGPoint(x: boardOrigin.x + 6 * cellSize, y: riverY)
        boardLayer.addChild(rightRiver)

        // Coordinate numbers (top and bottom)
        for dispC in 0..<9 {
            let x = boardOrigin.x + CGFloat(dispC) * cellSize
            let topNum = isFlipped ? (9 - dispC) : (dispC + 1)
            let botNum = isFlipped ? (dispC + 1) : (9 - dispC)

            let tLbl = SKLabelNode(text: "\(topNum)")
            tLbl.fontName = "HelveticaNeue-Bold"
            tLbl.fontSize = cellSize * 0.25
            tLbl.fontColor = pal.coordText
            tLbl.verticalAlignmentMode = .center
            tLbl.position = CGPoint(x: x, y: boardOrigin.y + gridH + cellSize * 0.58)
            boardLayer.addChild(tLbl)

            let bLbl = SKLabelNode(text: "\(botNum)")
            bLbl.fontName = "HelveticaNeue-Bold"
            bLbl.fontSize = cellSize * 0.25
            bLbl.fontColor = pal.coordText
            bLbl.verticalAlignmentMode = .center
            bLbl.position = CGPoint(x: x, y: boardOrigin.y - cellSize * 0.58)
            boardLayer.addChild(bLbl)
        }
    }

    // MARK: - Pieces
    private func rebuildPieces(animatedFrom move: Move?, prevBoard: [[Piece?]]? = nil) {
        piecesLayer.removeAllChildren()
        pieceNodes.removeAll()

        let radius = cellSize * 0.44

        for r in 0..<10 {
            for c in 0..<9 {
                guard let piece = currentBoard[r][c] else { continue }
                let node = makePieceNode(piece: piece, radius: radius)
                let targetPos = pointFor(r: r, c: c)

                if let m = move, m.toR == r && m.toC == c {
                    let fromPos = pointFor(r: m.fromR, c: m.fromC)
                    node.position = fromPos
                    node.zPosition = 5
                    let slide = SKAction.move(to: targetPos, duration: 0.18)
                    slide.timingMode = .easeOut
                    let liftUp = SKAction.scale(to: 1.12, duration: 0.09)
                    let liftDown = SKAction.scale(to: 1.0, duration: 0.09)
                    node.run(SKAction.group([slide, SKAction.sequence([liftUp, liftDown])])) {
                        node.zPosition = 1
                    }
                    if let prev = prevBoard, prev[m.toR][m.toC] != nil {
                        spawnCaptureFX(at: targetPos, side: piece.side)
                    }
                } else {
                    node.position = targetPos
                    if selectedSquare?.r == r && selectedSquare?.c == c {
                        node.setScale(1.12)
                        node.zPosition = 3
                    }
                }

                piecesLayer.addChild(node)
                pieceNodes["\(r),\(c)"] = node
            }
        }
    }

    private func updateSelectionScale() {
        for (key, node) in pieceNodes {
            let parts = key.split(separator: ",").compactMap { Int($0) }
            guard parts.count == 2 else { continue }
            let isSel = (selectedSquare?.r == parts[0] && selectedSquare?.c == parts[1])
            let scale: CGFloat = isSel ? 1.12 : 1
            if reduceMotion {
                node.setScale(scale)
            } else {
                node.run(SKAction.scale(to: scale, duration: 0.1))
            }
            node.zPosition = isSel ? 3 : 1
        }
    }

    private func makePieceNode(piece: Piece, radius: CGFloat) -> SKNode {
        let container = SKNode()
        let isRed = piece.side == .red

        switch currentTheme {
        case .forest:
            // 2.5D Stump (Red) & Moss Stone (Black) with separate shadow
            let shadowName = isRed ? "stump-shadow" : "moss-stone-shadow"
            if let sTex = AssetLoader.texture(named: shadowName, ext: "png", subdirectory: "Assets/forest") {
                sTex.filteringMode = .nearest
                let sSprite = SKSpriteNode(texture: sTex)
                sSprite.size = CGSize(width: radius * 2.25, height: radius * 2.25)
                sSprite.position = CGPoint(x: 0, y: -radius * 0.06)
                container.addChild(sSprite)
            }
            let tokenName = isRed ? "stump" : "moss-stone"
            if let tTex = AssetLoader.texture(named: tokenName, ext: "png", subdirectory: "Assets/forest") {
                tTex.filteringMode = .nearest
                let tSprite = SKSpriteNode(texture: tTex)
                tSprite.size = CGSize(width: radius * 2.25, height: radius * 2.25)
                container.addChild(tSprite)
            }
            addGlyph(
                to: container,
                piece: piece,
                radius: radius * 0.85,
                textColor: isRed ? UIColor(red: 0.36, green: 0.16, blue: 0.13, alpha: 1) : UIColor(red: 1.0, green: 0.93, blue: 0.72, alpha: 1),
                yOffset: radius * 0.14
            )

        case .nulltale:
            // Square RPG tiles (frame_plum / frame_steel)
            let shadow = SKShapeNode(rectOf: CGSize(width: radius * 1.95, height: radius * 1.95), cornerRadius: 4)
            shadow.fillColor = UIColor.black.withAlphaComponent(0.5)
            shadow.strokeColor = .clear
            shadow.position = CGPoint(x: 0, y: -3.5)
            container.addChild(shadow)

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
            let shadow = SKShapeNode(circleOfRadius: radius)
            shadow.fillColor = UIColor.black.withAlphaComponent(0.45)
            shadow.strokeColor = .clear
            shadow.position = CGPoint(x: 0, y: -3.5)
            container.addChild(shadow)

            let texName: String
            let rimColor: UIColor
            let txtColor: UIColor
            if currentTheme == .pixel {
                texName = isRed ? "pixel-piece-red" : "pixel-piece-blue"
                rimColor = isRed ? UIColor(red: 0.42, green: 0.14, blue: 0.11, alpha: 1) : UIColor(red: 0.12, green: 0.22, blue: 0.35, alpha: 1)
                txtColor = isRed ? UIColor(red: 0.56, green: 0.11, blue: 0.11, alpha: 1) : UIColor(red: 0.08, green: 0.16, blue: 0.28, alpha: 1)
            } else {
                texName = isRed ? "map-piece-red" : "map-piece-blue"
                rimColor = isRed ? UIColor(red: 0.42, green: 0.14, blue: 0.11, alpha: 1) : UIColor(red: 0.13, green: 0.22, blue: 0.25, alpha: 1)
                txtColor = isRed ? UIColor(red: 0.56, green: 0.11, blue: 0.11, alpha: 1) : UIColor(red: 0.11, green: 0.19, blue: 0.22, alpha: 1)
            }

            if let tex = AssetLoader.texture(named: texName, ext: "jpg", subdirectory: "Assets") {
                tex.filteringMode = .nearest
                let crop = SKCropNode()
                let mask = SKShapeNode(circleOfRadius: radius)
                mask.fillColor = .white
                crop.maskNode = mask

                let sprite = SKSpriteNode(texture: tex)
                sprite.size = CGSize(width: radius * 2.6, height: radius * 2.6)
                crop.addChild(sprite)
                container.addChild(crop)
            }

            let rim = SKShapeNode(circleOfRadius: radius)
            rim.fillColor = .clear
            rim.strokeColor = rimColor
            rim.lineWidth = 2.2
            container.addChild(rim)

            addGlyph(to: container, piece: piece, radius: radius * 0.92, textColor: txtColor, yOffset: 0)

        case .classic:
            // Classic ivory/wood 3D disc matching XiangQi-Mobile
            let shadow = SKShapeNode(circleOfRadius: radius)
            shadow.fillColor = UIColor.black.withAlphaComponent(0.38)
            shadow.strokeColor = .clear
            shadow.position = CGPoint(x: 0, y: -3.2)
            container.addChild(shadow)

            let disc = SKShapeNode(circleOfRadius: radius)
            disc.fillColor = UIColor(red: 0.96, green: 0.90, blue: 0.78, alpha: 1)
            disc.strokeColor = UIColor(red: 0.55, green: 0.38, blue: 0.22, alpha: 1)
            disc.lineWidth = 2.2
            container.addChild(disc)

            let innerHighlight = SKShapeNode(circleOfRadius: radius * 0.85)
            innerHighlight.fillColor = .clear
            innerHighlight.strokeColor = UIColor.white.withAlphaComponent(0.65)
            innerHighlight.lineWidth = 1.4
            container.addChild(innerHighlight)

            let txtColor = isRed
                ? UIColor(red: 0.72, green: 0.12, blue: 0.12, alpha: 1)
                : UIColor(red: 0.12, green: 0.16, blue: 0.22, alpha: 1)
            addGlyph(to: container, piece: piece, radius: radius, textColor: txtColor, yOffset: 0)
        }

        return container
    }

    private func addGlyph(to container: SKNode, piece: Piece, radius: CGFloat, textColor: UIColor, yOffset: CGFloat) {
        if currentPieceStyle == .calligraphy,
           let tex = AssetLoader.texture(named: piece.code, ext: "png", subdirectory: "Assets/calligraphy") {
            let sprite = SKSpriteNode(texture: tex)
            sprite.size = CGSize(width: radius * 1.75, height: radius * 1.75)
            sprite.position = CGPoint(x: 0, y: yOffset)
            // On dark backgrounds (e.g. Forest black moss-stone or Nulltale red plum), tint calligraphy for contrast
            if (currentTheme == .forest && piece.side == .black) || (currentTheme == .nulltale && piece.side == .red) {
                sprite.color = textColor
                sprite.colorBlendFactor = 0.85
            }
            container.addChild(sprite)
            return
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
        case .hanSimp:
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

        if let lm = lastMove {
            for (r, c) in [(lm.fromR, lm.fromC), (lm.toR, lm.toC)] {
                let box = SKShapeNode(rectOf: CGSize(width: cellSize * 0.96, height: cellSize * 0.96), cornerRadius: 6)
                box.strokeColor = UIColor(red: 1, green: 0.83, blue: 0.32, alpha: 1)
                box.fillColor = UIColor(red: 0.98, green: 0.82, blue: 0.28, alpha: 0.12)
                box.lineWidth = 2.0
                box.position = pointFor(r: r, c: c)
                addOutlinedHint(box)
            }
        }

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

        if let sel = selectedSquare {
            let ring = SKShapeNode(circleOfRadius: cellSize * 0.53)
            ring.strokeColor = UIColor(red: 1, green: 0.98, blue: 0.85, alpha: 1)
            ring.fillColor = .clear
            ring.lineWidth = 2.6
            ring.position = pointFor(r: sel.r, c: sel.c)
            addOutlinedHint(ring)
        }

        for m in legalMoves {
            let pt = pointFor(r: m.toR, c: m.toC)
            if currentBoard[m.toR][m.toC] != nil {
                let capRing = SKShapeNode(circleOfRadius: cellSize * 0.46)
                capRing.strokeColor = UIColor.systemRed.withAlphaComponent(0.92)
                capRing.fillColor = UIColor.systemRed.withAlphaComponent(0.18)
                capRing.lineWidth = 2.8
                capRing.position = pt
                hintsLayer.addChild(capRing)
            } else {
                let dot = SKShapeNode(circleOfRadius: cellSize * 0.14)
                dot.fillColor = UIColor.systemGreen.withAlphaComponent(0.88)
                dot.strokeColor = UIColor.white.withAlphaComponent(0.65)
                dot.lineWidth = 1.2
                dot.position = pt
                hintsLayer.addChild(dot)
            }
        }

        if let checkSide = inCheckSide,
           let kingSq = XiangqiEngine.findKing(currentBoard, side: checkSide) {
            let aura = SKShapeNode(circleOfRadius: cellSize * 0.50)
            aura.strokeColor = UIColor.systemRed
            aura.fillColor = UIColor.systemRed.withAlphaComponent(0.25)
            aura.lineWidth = 3.0
            aura.position = pointFor(r: kingSq.r, c: kingSq.c)
            if !reduceMotion {
                aura.run(SKAction.repeatForever(SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.35, duration: 0.35),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.35)
                ])))
            }
            hintsLayer.addChild(aura)
        }
    }

    // MARK: - Particle FX & Ambience
    private func addOutlinedHint(_ hint: SKShapeNode) {
        let outline = SKShapeNode()
        outline.path = hint.path
        outline.position = hint.position
        outline.lineWidth = hint.lineWidth + 2.5
        outline.strokeColor = UIColor(white: 0.08, alpha: 1)
        hintsLayer.addChild(outline)
        hint.zPosition = 1
        hintsLayer.addChild(hint)
    }

    private func spawnCaptureFX(at pos: CGPoint, side: Side) {
        let color = side == .red ? UIColor.systemOrange : UIColor.systemCyan
        for _ in 0..<12 {
            let spark = SKShapeNode(circleOfRadius: CGFloat.random(in: 2.2...4.5))
            spark.fillColor = color
            spark.strokeColor = .clear
            spark.position = pos
            fxLayer.addChild(spark)

            let angle = CGFloat.random(in: 0...(2 * .pi))
            let dist = CGFloat.random(in: cellSize * 0.35...cellSize * 0.95)
            let dest = CGPoint(x: pos.x + cos(angle) * dist, y: pos.y + sin(angle) * dist)
            let move = SKAction.move(to: dest, duration: 0.32)
            move.timingMode = .easeOut
            let fade = SKAction.fadeOut(withDuration: 0.32)
            spark.run(SKAction.sequence([SKAction.group([move, fade]), SKAction.removeFromParent()]))
        }
    }

    private func rebuildAmbience() {
        ambienceLayer.removeAllChildren()
        guard !reduceMotion, currentTheme == .forest || currentTheme == .nulltale else { return }

        let count = 14
        let color: UIColor = currentTheme == .forest
            ? UIColor(red: 0.72, green: 0.98, blue: 0.54, alpha: 0.65)
            : UIColor(red: 0.85, green: 0.45, blue: 0.98, alpha: 0.50)

        for _ in 0..<count {
            let mote = SKShapeNode(circleOfRadius: CGFloat.random(in: 1.8...3.6))
            mote.fillColor = color
            mote.strokeColor = .clear
            mote.glowWidth = 3.0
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
