import CoreText
import SpriteKit
import UIKit

extension XiangqiBoardScene {
    func makePieceNode(piece: Piece, radius: CGFloat) -> PieceNode {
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

    func texturedDiscTexture(named name: String, rimColor: UIColor, baseColor: UIColor) -> SKTexture? {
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

    func makeDiscTexture(isRed: Bool) -> SKTexture {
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

    func lightGlyph(for piece: Piece, color: UIColor) -> SKTexture? {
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

    func thaoThuGlyph(for piece: Piece, yOffset: CGFloat) -> SKSpriteNode? {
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

    func addGlyph(to container: SKNode, piece: Piece, radius pieceRadius: CGFloat, textColor: UIColor, yOffset: CGFloat) {
        let radius = pieceRadius * 0.92
        if currentPieceStyle == .woodGrain {
            let needsLightInk = currentTheme == .nulltale && piece.side == .red
            if let texture = WoodGrainArt.letteringTexture(for: piece, tint: needsLightInk ? textColor : nil) {
                let sprite = SKSpriteNode(texture: texture, size: CGSize(width: radius * 1.9, height: radius * 1.824))
                sprite.position.y = yOffset
                container.addChild(sprite)
                return
            }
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

    func rebuildCountdownOverlay(animated: Bool) {
        countdownLayer.removeAllChildren()
        guard let number = countdownNumber, number > 0 else { return }

        let center = CGPoint(x: boardOrigin.x + cellSize * 4, y: boardOrigin.y + cellSize * 4.5)
        let radius = cellSize * 0.44

        let container = SKNode()
        container.position = center

        let textColor: UIColor
        switch currentTheme {
        case .nulltale:
            textColor = UIColor(red: 1.0, green: 0.91, blue: 0.78, alpha: 1)
        case .pixel:
            textColor = boardColor(0x991b1b)
        case .paperMap:
            textColor = boardColor(0x8f1d1d)
        case .woodGrain:
            textColor = WoodGrainArt.inkColor(for: .red)
        case .classic:
            textColor = UIColor(red: 0.60, green: 0.10, blue: 0.11, alpha: 1)
        }

        let lbl = SKLabelNode(text: "\(number)")
        switch currentPieceStyle {
        case .calligraphy, .hanSeal, .woodGrain:
            lbl.fontName = "ZhiMangXing-Regular"
            lbl.fontSize = radius * 1.18
        case .hanSimp:
            lbl.fontName = "PingFangSC-Semibold"
            lbl.fontSize = radius * 1.10
        case .vi:
            lbl.fontName = "HelveticaNeue-Bold"
            lbl.fontSize = radius * 1.05
        case .hanKai, .both:
            lbl.fontName = "PingFangTC-Semibold"
            lbl.fontSize = radius * 1.10
        }
        lbl.fontColor = textColor
        lbl.verticalAlignmentMode = .center
        lbl.horizontalAlignmentMode = .center
        lbl.zPosition = 10
        container.addChild(lbl)

        countdownLayer.addChild(container)
        if animated && !reduceMotion {
            container.setScale(0.72)
            let popUp = SKAction.scale(to: 1.08, duration: 0.13)
            popUp.timingMode = .easeOut
            let settle = SKAction.scale(to: 1.0, duration: 0.09)
            settle.timingMode = .easeInEaseOut
            container.run(SKAction.sequence([popUp, settle]))
        }
    }
}
