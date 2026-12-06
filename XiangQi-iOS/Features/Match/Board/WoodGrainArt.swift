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
        guard let texture = AssetLoader.texture(named: name, ext: "png", subdirectory: directory) else { return nil }
        texture.filteringMode = .linear
        texture.usesMipmaps = true
        return texture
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

    static func faceTexture(for piece: Piece) -> SKTexture? {
        texture("grain-face-\(piece.code)")
    }

    private static var glyphTextures: [String: SKTexture] = [:]

    static func letteringTexture(for piece: Piece, tint: UIColor? = nil) -> SKTexture? {
        let key = tint == nil ? piece.code : "\(piece.code)-tinted"
        if let cached = glyphTextures[key] { return cached }
        guard let source = AssetLoader.uiImage(named: "grain-face-\(piece.code)", ext: "png", subdirectory: directory) else {
            return nil
        }
        let size = source.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(source.scale, 2)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            let inner = CGRect(origin: .zero, size: size).insetBy(dx: 4.5, dy: 4.5)
            context.addEllipse(in: inner)
            context.clip()
            source.draw(in: CGRect(origin: .zero, size: size))
            if let tint {
                context.setBlendMode(.sourceIn)
                context.setFillColor(tint.cgColor)
                context.fill(CGRect(origin: .zero, size: size))
            }
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        texture.usesMipmaps = true
        glyphTextures[key] = texture
        return texture
    }

    static func inkColor(for side: Side) -> UIColor {
        side == .red ? UIColor(red: 0.52, green: 0.12, blue: 0.07, alpha: 1)
            : UIColor(red: 0.16, green: 0.13, blue: 0.10, alpha: 1)
    }

    final class PieceArt: SKNode {
        private let body = SKSpriteNode()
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
            let faceSize = CGSize(width: 75 * unit, height: 72 * unit)
            if let customLettering {
                let ring = SKSpriteNode(texture: WoodGrainArt.texture("grain-ring-\(piece.side.rawValue)"), size: faceSize)
                ink.addChild(ring)
                customLettering.zPosition = 1
                ink.addChild(customLettering)
            } else if let faceTexture = WoodGrainArt.faceTexture(for: piece) {
                let face = SKSpriteNode(texture: faceTexture, size: faceSize)
                ink.addChild(face)
            } else {
                let ring = SKSpriteNode(texture: WoodGrainArt.texture("grain-ring-\(piece.side.rawValue)"), size: faceSize)
                ink.addChild(ring)
                let letter = SKLabelNode(text: piece.traditionalChar)
                letter.fontName = "PingFangTC-Semibold"
                letter.fontSize = 50 * unit
                letter.fontColor = WoodGrainArt.inkColor(for: piece.side)
                letter.verticalAlignmentMode = .center
                letter.zPosition = 1
                ink.addChild(letter)
            }
            cover.size = CGSize(width: 63 * unit, height: 63 * unit)
            ink.zPosition = 1
            cover.zPosition = 2
            addChild(body)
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
                applyFrame(settledFrame)
                setHandling(height: 0, width: 1, length: 1)
                return
            }

            let frames = pose == .lift ? clip : clip + [rest]
            let textures = frames.map { WoodGrainArt.texture($0.base) }
            let initialHeight = liftHeight
            let initialScale = CGSize(width: xScale, height: yScale)
            let needsHandlingSettle = drivesHandling && (
                abs(initialHeight) > 0.001 ||
                abs(initialScale.width - 1) > 0.001 ||
                abs(initialScale.height - 1) > 0.001
            )
            if pose.isReveal {
                setHandling(height: 0, width: 1, length: 1)
                applyFrame(first, texture: textures[0])
            }

            let duration = pose.duration
            let playback = SKAction.customAction(withDuration: duration) { [weak self] _, elapsed in
                guard let self else { return }
                if drivesHandling {
                    if needsHandlingSettle {
                        let settleFraction = Self.ease(min(1, elapsed / min(0.05, duration)))
                        self.setHandling(
                            height: self.blend(initialHeight, 0, settleFraction),
                            width: self.blend(initialScale.width, 1, settleFraction),
                            length: self.blend(initialScale.height, 1, settleFraction)
                        )
                    } else {
                        self.setHandling(height: 0, width: 1, length: 1)
                    }
                }
                let time = min(1, elapsed / duration)
                let progress = pose.isReveal ? Self.smootherstep(time) : time
                let index = min(frames.count - 1, Int(progress * CGFloat(frames.count)))
                self.applyFrame(frames[index], texture: textures[index])
            }
            let finish = SKAction.run { [weak self] in
                self?.applyFrame(settledFrame)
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

            let chooseClip = WoodGrainArt.clips[Pose.lift.rawValue] ?? []
            let frames: [Frame]
            if let matchedIndex = chooseClip.lastIndex(where: { $0.base == displayedAttachment }) {
                frames = Array(chooseClip[0...matchedIndex].reversed()) + [rest]
            } else {
                frames = [rest]
            }
            let textures = frames.map { WoodGrainArt.texture($0.base) }
            let startHeight = liftHeight
            let startScale = CGSize(width: xScale, height: yScale)
            let actionDuration = max(0.001, duration)

            let settle = SKAction.customAction(withDuration: actionDuration) { [weak self] _, elapsed in
                guard let self else { return }
                let progress = Self.ease(min(1, elapsed / CGFloat(actionDuration)))
                let index = min(frames.count - 1, Int(progress * CGFloat(frames.count)))
                self.applyFrame(frames[index], texture: textures[index])
                self.setHandling(
                    height: startHeight * (1 - progress),
                    width: startScale.width + (1 - startScale.width) * progress,
                    length: startScale.height + (1 - startScale.height) * progress
                )
            }
            let finish = SKAction.run { [weak self] in
                guard let self else { return }
                self.applyFrame(rest, texture: textures.last ?? nil)
                self.setHandling(height: 0, width: 1, length: 1)
                self.pose = .rest
            }
            run(.sequence([settle, finish]), withKey: "grain-pose")
        }

        private func restoreArtwork() {
            if let rest = WoodGrainArt.clips[Pose.rest.rawValue]?.last { applyFrame(rest) }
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

        private func applyFrame(_ frame: Frame, texture: SKTexture? = nil) {
            displayedAttachment = frame.base
            body.texture = texture ?? WoodGrainArt.texture(frame.base)
            body.alpha = 1
            place(body, at: frame.body)
            place(ink, at: frame.ink)
            ink.alpha = frame.inkVisible ? 1 : 0

            if let coverName = frame.cover, let coverTransform = frame.coverPose {
                cover.texture = WoodGrainArt.texture(coverName)
                place(cover, at: coverTransform)
                cover.alpha = 1
            } else {
                cover.alpha = 0
            }
        }

        private func blend(_ start: CGFloat, _ end: CGFloat, _ fraction: CGFloat) -> CGFloat {
            start + (end - start) * fraction
        }

        private func place(_ node: SKNode, at pose: [CGFloat]) {
            node.position = CGPoint(x: pose[0] * unit, y: pose[1] * unit)
            node.xScale = pose[2]
            node.yScale = pose[3]
        }
    }
}
