import SwiftUI

struct ThemeBackdropView: View {
    let theme: VisualTheme

    var body: some View {
        GeometryReader { geo in
            ZStack {
                baseGradient

                if let image = themeImage {
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(theme == .classic ? .high : .none)
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .opacity(theme == .forest ? 0.72 : 0.56)
                }

                RadialGradient(
                    colors: [.clear, Color.black.opacity(theme == .forest ? 0.28 : 0.52)],
                    center: .center,
                    startRadius: 140,
                    endRadius: 560
                )
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
    }

    private var baseGradient: LinearGradient {
        switch theme {
        case .classic:
            return LinearGradient(
                colors: [Color(red: 0.14, green: 0.12, blue: 0.10), Color(red: 0.08, green: 0.07, blue: 0.06)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .pixel:
            return LinearGradient(
                colors: [Color(red: 0.11, green: 0.13, blue: 0.12), Color(red: 0.06, green: 0.07, blue: 0.06)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .paperMap:
            return LinearGradient(
                colors: [Color(red: 0.20, green: 0.15, blue: 0.10), Color(red: 0.11, green: 0.08, blue: 0.05)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .nulltale:
            return LinearGradient(
                colors: [Color(red: 0.17, green: 0.12, blue: 0.18), Color(red: 0.08, green: 0.06, blue: 0.09)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .forest:
            return LinearGradient(
                colors: [Color(red: 0.14, green: 0.20, blue: 0.11), Color(red: 0.07, green: 0.11, blue: 0.06)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var themeImage: UIImage? {
        switch theme {
        case .classic: return nil
        case .pixel: return AssetLoader.uiImage(named: "pixel-bg", ext: "jpg", subdirectory: "Assets")
        case .paperMap: return AssetLoader.uiImage(named: "map-bg", ext: "jpg", subdirectory: "Assets")
        case .nulltale: return AssetLoader.uiImage(named: "frame_dark", ext: "png", subdirectory: "Assets/nulltale")
        case .forest: return AssetLoader.uiImage(named: "glade-portrait", ext: "png", subdirectory: "Assets/forest")
        }
    }
}
