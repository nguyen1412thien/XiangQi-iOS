import SwiftUI

struct ThemeBackdropView: View {
    @Environment(\.colorScheme) private var colorScheme

    let theme: VisualTheme
    var showTexture: Bool = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: theme.backdropColors(for: colorScheme),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [
                    theme.accentColor(for: colorScheme).opacity(colorScheme == .dark ? 0.18 : 0.22),
                    .clear
                ],
                center: .top,
                startRadius: 30,
                endRadius: 420
            )

            if showTexture, let image = themeImage {
                GeometryReader { geo in
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(theme == .classic || theme == .woodGrain ? .high : .none)
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .opacity(textureOpacity)
                }

                RadialGradient(
                    colors: [.clear, Color.black.opacity(colorScheme == .dark ? 0.45 : 0.14)],
                    center: .center,
                    startRadius: 140,
                    endRadius: 560
                )
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.28), value: theme)
    }

    private var textureOpacity: Double {
        if colorScheme == .dark {
            return theme == .woodGrain ? 0.42 : 0.36
        }
        return theme == .woodGrain ? 0.18 : 0.14
    }

    private var themeImage: UIImage? {
        switch theme {
        case .classic: return nil
        case .woodGrain: return AssetLoader.uiImage(named: "grain-backdrop", ext: "jpg", subdirectory: WoodGrainArt.directory)
        case .pixel: return AssetLoader.uiImage(named: "pixel-bg", ext: "jpg", subdirectory: "Assets/pixel")
        case .paperMap: return AssetLoader.uiImage(named: "map-bg", ext: "jpg", subdirectory: "Assets/paper-map")
        case .nulltale: return nil
        }
    }
}
