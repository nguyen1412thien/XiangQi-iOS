import CoreText
import SpriteKit
import UIKit

@MainActor
enum WoodGrainArt {
    static let directory = "Assets/wood-grain"

    enum Pose: String {
        case rest = "nomal"
        case lift = "choose"
        case land = "luo"
        case capture = "chi"
        case revealRed = "open_red"
        case revealBlack = "open_black"

        var duration: TimeInterval {
            // Match the source Spine clip timing used by the wood-grain assets.
            switch self {
            case .rest: 0
            case .lift: 0.15
            case .land: 0.22
            case .capture: 0.32
            case .revealRed, .revealBlack: 0.48
            }
        }

        var isReveal: Bool { self == .revealRed || self == .revealBlack }
    }

    private struct Frame: Decodable {
        let base: String
        let body: [CGFloat]
        let ink: [CGFloat]
        let inkVisible: Bool
        let cover: String?
        let coverPose: [CGFloat]?
    }

    // The source Spine clips are sampled at 30 fps. The scene interpolates
    // transforms and blends attachment changes at the display frame rate.
    private static let clips: [String: [Frame]] = {
        let url = Bundle.main.url(forResource: "grain-effects", withExtension: "json", subdirectory: directory)
            ?? Bundle.main.url(forResource: "grain-effects", withExtension: "json")
        guard let url, let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: [Frame]].self, from: data)) ?? [:]
    }()

    static func texture(_ name: String) -> SKTexture? {
        AssetLoader.texture(named: name, ext: "png", subdirectory: directory)
    }

    static func preloadRevealTextures(completion: @escaping @MainActor @Sendable () -> Void) {
        let names = Set([Pose.revealRed, .revealBlack].flatMap { pose in
            clips[pose.rawValue, default: []].map(\.base)
        })
        let textures = names.compactMap(texture)
        SKTexture.preload(textures) {
            Task { @MainActor in
                completion()
            }
        }
    }

    private static let letteringFont: CTFont? = {
        let url = Bundle.main.url(forResource: "XiangQiVanGo-Regular", withExtension: "ttf", subdirectory: directory)
            ?? Bundle.main.url(forResource: "XiangQiVanGo-Regular", withExtension: "ttf")
        guard let url, let provider = CGDataProvider(url: url as CFURL),
              let font = CGFont(provider) else { return nil }
        return CTFontCreateWithGraphicsFont(font, 100, nil, nil)
    }()
    private static var letteringTextures: [String: SKTexture] = [:]

    static func letteringTexture(for piece: Piece) -> SKTexture? {
        if let texture = letteringTextures[piece.code] { return texture }
        guard let font = letteringFont, var character = piece.traditionalChar.utf16.first else { return nil }
        var glyph: CGGlyph = 0
        guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1),
              let path = CTFontCreatePathForGlyph(font, glyph, nil) else { return nil }

        let canvas = CGSize(width: 75, height: 72)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: canvas, format: format).image { renderer in
            let context = renderer.cgContext
            context.translateBy(x: 0, y: canvas.height)
            context.scaleBy(x: 1, y: -1)
            context.addPath(path)
            context.setFillColor(UIColor.white.cgColor)
            context.fillPath()
        }
        let texture = SKTexture(image: image)
        letteringTextures[piece.code] = texture
        return texture
    }

    static func inkColor(for side: Side) -> UIColor {
        side == .red ? UIColor(red: 0.52, green: 0.12, blue: 0.07, alpha: 1)
            : UIColor(red: 0.16, green: 0.13, blue: 0.10, alpha: 1)
    }

    final class PieceArt: SKNode {
        private let body = SKSpriteNode()
        private let nextBody = SKSpriteNode()
        private let ink = SKNode()
        private let cover = SKSpriteNode()
        private let unit: CGFloat
        private var displayedAttachment = ""
        let side: Side
        private(set) var pose: Pose = .rest

        init(piece: Piece, cellSize: CGFloat, customLettering: SKNode? = nil) {
            side = piece.side
            unit = cellSize / 86
            super.init()
            body.size = CGSize(width: 140 * unit, height: 140 * unit)
            nextBody.size = body.size
            nextBody.zPosition = 0.5
            let faceSize = CGSize(width: 75 * unit, height: 72 * unit)
            let ring = SKSpriteNode(texture: WoodGrainArt.texture("grain-ring-\(piece.side.rawValue)"), size: faceSize)
            let color = WoodGrainArt.inkColor(for: piece.side)
            ink.addChild(ring)
            if let customLettering {
                customLettering.zPosition = 1
                ink.addChild(customLettering)
            } else if let texture = WoodGrainArt.letteringTexture(for: piece) {
                let letter = SKSpriteNode(texture: texture, size: faceSize)
                letter.color = color
                letter.colorBlendFactor = 1
                letter.zPosition = 1
                ink.addChild(letter)
            } else {
                let letter = SKLabelNode(text: piece.traditionalChar)
                letter.fontName = "PingFangTC-Semibold"
                letter.fontSize = 50 * unit
                letter.fontColor = color
                letter.verticalAlignmentMode = .center
                letter.zPosition = 1
                ink.addChild(letter)
            }
            cover.size = CGSize(width: 63 * unit, height: 63 * unit)
            ink.zPosition = 1
            cover.zPosition = 2
            addChild(body)
            addChild(nextBody)
            addChild(ink)
            addChild(cover)
            show(.rest)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        func show(_ pose: Pose, animated: Bool = false, delay: TimeInterval = 0, drivesHandling: Bool = true) {
            prepareForTravel()
            self.pose = pose
            guard let clip = WoodGrainArt.clips[pose.rawValue], let first = clip.first, let last = clip.last,
                  let rest = WoodGrainArt.clips[Pose.rest.rawValue]?.last else { return }
            let settledFrame = pose == .lift ? last : rest
            guard animated, clip.count > 1 else {
                apply(settledFrame, to: settledFrame, fraction: 0)
                setHandling(height: 0, width: 1, length: 1)
                return
            }

            let frames = pose == .lift ? clip : clip + [rest]
            let textures = frames.map { WoodGrainArt.texture($0.base) }
            let start = Frame(base: displayedAttachment, body: transform(of: body), ink: transform(of: ink),
                              inkVisible: ink.alpha > 0, cover: nil, coverPose: nil)
            let outgoingTexture = body.alpha >= nextBody.alpha ? body.texture : nextBody.texture
            let initialHeight = liftHeight
            let initialScale = CGSize(width: xScale, height: yScale)
            let transition: TimeInterval = pose == .lift ? 0.02 :
                (pose.isReveal || pose == .land || pose == .capture ? 0 : 0.04)
            if pose.isReveal {
                setHandling(height: 0, width: 1, length: 1)
                apply(first, to: first, fraction: 0, textures: (textures[0], nil))
            }

            let duration = pose.duration
            let playback = SKAction.customAction(withDuration: transition + duration) { [weak self] _, elapsed in
                guard let self else { return }
                if elapsed < transition {
                    // Start the atlas clip from the pose the player actually sees,
                    // including any remaining height from the move between squares.
                    let fraction = Self.ease(elapsed / transition)
                    self.apply(start, to: first, fraction: fraction, textures: (outgoingTexture, textures[0]))
                    if drivesHandling {
                        self.setHandling(height: self.blend(initialHeight, 0, fraction),
                                         width: self.blend(initialScale.width, 1, fraction),
                                         length: self.blend(initialScale.height, 1, fraction))
                    }
                    return
                }

                if drivesHandling { self.setHandling(height: 0, width: 1, length: 1) }
                let time = min(1, (elapsed - transition) / duration)
                let progress = pose.isReveal ? Self.smootherstep(time) : time
                let sample = progress * CGFloat(frames.count - 1)
                let index = min(frames.count - 2, Int(sample))
                self.apply(frames[index], to: frames[index + 1], fraction: sample - CGFloat(index),
                           textures: (textures[index], textures[index + 1]))
            }
            let finish = SKAction.run { [weak self] in
                self?.apply(settledFrame, to: settledFrame, fraction: 0)
                if drivesHandling { self?.setHandling(height: 0, width: 1, length: 1) }
                if pose != .lift { self?.pose = .rest }
            }
            let actions = delay > 0 ? [.wait(forDuration: delay), playback, finish] : [playback, finish]
            run(.sequence(actions), withKey: "grain-pose")
        }

        private var cellSize: CGFloat { unit * 86 }
        var liftHeight: CGFloat { position.y / cellSize }

        func prepareForTravel() {
            removeAction(forKey: "grain-pose")
            if pose.isReveal { restoreArtwork() }
        }

        func updateTravel(height: CGFloat, progress: CGFloat, startingScale: CGSize) {
            let stretch = 0.025 * sin(.pi * progress)
            setHandling(height: height, width: blend(startingScale.width, 1, progress) + stretch,
                        length: blend(startingScale.height, 1, progress) - stretch * 0.6)
        }

        func settleAfterDeselection(duration: TimeInterval) {
            prepareForTravel()
            guard let rest = WoodGrainArt.clips[Pose.rest.rawValue]?.last else {
                setHandling(height: 0, width: 1, length: 1)
                pose = .rest
                return
            }

            let start = Frame(
                base: displayedAttachment,
                body: transform(of: body),
                ink: transform(of: ink),
                inkVisible: ink.alpha > 0,
                cover: nil,
                coverPose: nil
            )
            let outgoingTexture = body.alpha >= nextBody.alpha ? body.texture : nextBody.texture
            let restTexture = WoodGrainArt.texture(rest.base)
            let startHeight = liftHeight
            let startScale = CGSize(width: xScale, height: yScale)
            let actionDuration = max(0.001, duration)

            let settle = SKAction.customAction(withDuration: actionDuration) { [weak self] _, elapsed in
                guard let self else { return }
                let progress = Self.ease(min(1, elapsed / CGFloat(actionDuration)))
                self.apply(start, to: rest, fraction: progress, textures: (outgoingTexture, restTexture))
                self.setHandling(
                    height: startHeight * (1 - progress),
                    width: startScale.width + (1 - startScale.width) * progress,
                    length: startScale.height + (1 - startScale.height) * progress
                )
            }
            let finish = SKAction.run { [weak self] in
                guard let self else { return }
                self.apply(rest, to: rest, fraction: 0, textures: (restTexture, restTexture))
                self.setHandling(height: 0, width: 1, length: 1)
                self.pose = .rest
            }
            run(.sequence([settle, finish]), withKey: "grain-pose")
        }

        private func restoreArtwork() {
            if let rest = WoodGrainArt.clips[Pose.rest.rawValue]?.last { apply(rest, to: rest, fraction: 0) }
        }

        private func setHandling(height: CGFloat, width: CGFloat, length: CGFloat) {
            position.y = height * cellSize
            xScale = width
            yScale = length
        }

        private static func ease(_ time: CGFloat) -> CGFloat {
            time * time * (3 - 2 * time)
        }

        private static func smootherstep(_ time: CGFloat) -> CGFloat {
            let t = min(max(time, 0), 1)
            return t * t * t * (t * (t * 6 - 15) + 10)
        }

        private func apply(
            _ start: Frame,
            to end: Frame,
            fraction: CGFloat,
            textures: (SKTexture?, SKTexture?)? = nil
        ) {
            let changesBody = start.base != end.base
            displayedAttachment = fraction < 0.5 ? start.base : end.base
            body.texture = textures?.0 ?? WoodGrainArt.texture(start.base)
            // Keep the shared wood surface opaque while the outline changes.
            body.alpha = changesBody ? min(1, 2 * (1 - fraction)) : 1
            nextBody.alpha = changesBody ? min(1, 2 * fraction) : 0
            nextBody.texture = changesBody ? textures?.1 : nil
            place(body, from: start.body, to: end.body, fraction: fraction)
            place(nextBody, at: transform(of: body))
            place(ink, from: start.ink, to: end.ink, fraction: fraction)
            ink.alpha = blend(start.inkVisible ? 1 : 0, end.inkVisible ? 1 : 0, fraction)

            if let coverName = start.cover ?? end.cover,
               let coverTransform = start.coverPose ?? end.coverPose {
                cover.texture = WoodGrainArt.texture(coverName)
                place(cover, from: start.coverPose ?? coverTransform, to: end.coverPose ?? coverTransform,
                      fraction: fraction)
                cover.alpha = blend(start.cover == nil ? 0 : 1, end.cover == nil ? 0 : 1, fraction)
            } else {
                cover.alpha = 0
            }
        }

        private func blend(_ start: CGFloat, _ end: CGFloat, _ fraction: CGFloat) -> CGFloat {
            start + (end - start) * fraction
        }

        private func transform(of node: SKNode) -> [CGFloat] {
            [node.position.x / unit, node.position.y / unit, node.xScale, node.yScale]
        }

        private func place(_ node: SKNode, from start: [CGFloat], to end: [CGFloat], fraction: CGFloat) {
            place(node, at: [
                blend(start[0], end[0], fraction), blend(start[1], end[1], fraction),
                blend(start[2], end[2], fraction), blend(start[3], end[3], fraction)
            ])
        }

        private func place(_ node: SKNode, at pose: [CGFloat]) {
            node.position = CGPoint(x: pose[0] * unit, y: pose[1] * unit)
            node.xScale = pose[2]
            node.yScale = pose[3]
        }
    }
}
