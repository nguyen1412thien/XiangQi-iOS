import UIKit
import SpriteKit

@MainActor
enum AssetLoader {
    private static let textures: NSCache<NSString, SKTexture> = {
        let cache = NSCache<NSString, SKTexture>()
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()

    static func uiImage(named name: String, ext: String, subdirectory: String? = nil) -> UIImage? {
        if let sub = subdirectory,
           let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: sub),
           let img = UIImage(contentsOfFile: url.path) {
            return img
        }
        if let url = Bundle.main.url(forResource: name, withExtension: ext),
           let img = UIImage(contentsOfFile: url.path) {
            return img
        }
        return UIImage(named: name)
    }

    static func texture(named name: String, ext: String, subdirectory: String? = nil) -> SKTexture? {
        let key = "\(subdirectory ?? "")/\(name).\(ext)" as NSString
        if let texture = textures.object(forKey: key) { return texture }
        guard let img = uiImage(named: name, ext: ext, subdirectory: subdirectory) else { return nil }

        let texture = SKTexture(image: img)
        let bytes = Int(img.size.width * img.size.height * img.scale * img.scale) * 4
        textures.setObject(texture, forKey: key, cost: bytes)
        return texture
    }
}
