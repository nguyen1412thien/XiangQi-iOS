import CoreText
import SpriteKit
import UIKit

extension XiangqiBoardScene {
    func ambienceMoteTexture() -> SKTexture {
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
    func rebuildAmbience() {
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
