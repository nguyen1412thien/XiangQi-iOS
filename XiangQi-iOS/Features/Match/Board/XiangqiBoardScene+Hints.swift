import CoreText
import SpriteKit
import UIKit

extension XiangqiBoardScene {
    // MARK: - Hints & Indicators
    func rebuildHints() {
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

    func updatePieceOutlines() {
        let showLastMove = currentTheme != .woodGrain || !awaitingMoveContact
        let lastDestination = showLastMove ? lastMove.map { BoardSquare(r: $0.toR, c: $0.toC) } : nil
        for (square, piece) in pieceNodes {
            piece.outline?.removeFromParent()
            piece.outline = nil
            let selected = square == selectedSquare && piece !== movingPiece && piece !== draggedNode
            guard selected || square == lastDestination else { continue }

            if currentTheme == .woodGrain {
                guard square == lastDestination, !selected else { continue }
                if legalMoves.contains(where: { $0.toR == square.r && $0.toC == square.c }) { continue }
                let occupant = currentBoard[square.r][square.c]
                if !awaitingMoveContact, occupant?.type == .king, occupant?.side == inCheckSide { continue }
                if let ring = woodGrainRing(scale: 1.10, tint: woodMoveMarkerColor) {
                    ring.position = pointFor(r: square.r, c: square.c)
                    ring.zPosition = 1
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

    func woodGrainRing(scale: CGFloat, tint: UIColor?) -> SKSpriteNode? {
        guard let texture = WoodGrainArt.texture("grain-selection") else { return nil }
        let size = cellSize * scale
        let ring = SKSpriteNode(texture: texture, size: CGSize(width: size, height: size))
        if let tint {
            ring.color = tint
            ring.colorBlendFactor = 1
        }
        return ring
    }

    var woodMoveMarkerColor: UIColor { .white }

    func pieceOutline(radius: CGFloat) -> SKShapeNode {
        if currentTheme == .nulltale {
            let size = CGSize(width: radius * 2, height: radius * 2)
            return SKShapeNode(rectOf: size, cornerRadius: cellSize * 0.07)
        }
        return SKShapeNode(circleOfRadius: radius)
    }

    func rebuildMoveTrail() {
        moveTrailLayer.removeAllChildren()
        guard currentTheme != .woodGrain || !awaitingMoveContact else { return }
        if let move = lastMove, let piece = currentBoard[move.toR][move.toC] {
            drawMoveTrail(move, side: piece.side)
        }
    }

    func drawMoveTrail(_ move: Move, side: Side) {
        let origin = pointFor(r: move.fromR, c: move.fromC)
        let target = pointFor(r: move.toR, c: move.toC)
        guard origin != target else { return }

        if currentTheme == .woodGrain,
           let texture = WoodGrainArt.texture("grain-last-point") {
            let size = cellSize * 0.36
            let point = SKSpriteNode(texture: texture, size: CGSize(width: size, height: size))
            point.position = origin
            point.color = woodMoveMarkerColor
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

    func drawLegalDestination(at point: CGPoint) {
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

    func legalDotTexture() -> SKTexture {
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

    func addHintSprite(_ name: String, at point: CGPoint, scale: CGFloat, to layer: SKNode) {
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

    func drawCaptureTarget(at point: CGPoint) {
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
}
