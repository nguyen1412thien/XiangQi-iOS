import CoreText
import SpriteKit
import UIKit

extension XiangqiBoardScene {
    // MARK: - Board Drawing
    func boardColor(_ rgb: UInt32, alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: alpha)
    }

    var boardInk: UInt32 {
        switch currentTheme {
        case .classic, .woodGrain: 0x4e3518
        case .pixel: 0xb2ab98
        case .paperMap: 0x3b2616
        case .nulltale: 0xd4945e
        }
    }

    func rebuildBoard() {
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

    func flattenBoardLayer() {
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

    func drawBoardSurface(around grid: CGRect) {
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

    func drawSurfaceTexture(in panel: CGRect, radius: CGFloat) {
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

    func drawDungeonTiles(in grid: CGRect) {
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

    func drawGrid(in grid: CGRect) {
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

    func drawBoardLabels(in grid: CGRect) {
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
}
