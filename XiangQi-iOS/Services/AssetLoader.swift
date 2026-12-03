import UIKit
import SpriteKit

enum AssetLoader {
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
        guard let img = uiImage(named: name, ext: ext, subdirectory: subdirectory) else { return nil }
        return SKTexture(image: img)
    }
}
