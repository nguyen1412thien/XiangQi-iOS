import SwiftUI

enum VisualTheme: String, Codable, CaseIterable, Identifiable {
    case classic
    case pixel
    case paperMap = "paper-map"
    case nulltale
    case woodGrain = "wood-grain"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: return "Cổ điển (Gỗ 2D)"
        case .pixel: return "Đền Đá Cổ (Pixel)"
        case .paperMap: return "Bản Đồ Cổ (Giấy Da)"
        case .nulltale: return "Hầm Ngục Tối (Pixel)"
        case .woodGrain: return "Vân Gỗ"
        }
    }

    var accentColor: Color {
        accentColor(for: .dark)
    }

    func accentColor(for colorScheme: ColorScheme) -> Color {
        switch (self, colorScheme) {
        case (.classic, .light):
            return Color(red: 0.58, green: 0.19, blue: 0.14)
        case (.classic, _):
            return Color(red: 1.0, green: 0.66, blue: 0.58)
        case (.woodGrain, .light):
            return Color(red: 0.62, green: 0.36, blue: 0.14)
        case (.woodGrain, _):
            return Color(red: 0.91, green: 0.70, blue: 0.43)
        case (.pixel, .light):
            return Color(red: 0.14, green: 0.48, blue: 0.56)
        case (.pixel, _):
            return Color(red: 0.45, green: 0.78, blue: 0.85)
        case (.paperMap, .light):
            return Color(red: 0.62, green: 0.30, blue: 0.12)
        case (.paperMap, _):
            return Color(red: 0.86, green: 0.56, blue: 0.34)
        case (.nulltale, .light):
            return Color(red: 0.48, green: 0.24, blue: 0.68)
        case (.nulltale, _):
            return Color(red: 0.76, green: 0.52, blue: 0.94)
        }
    }

    var sealBackground: Color {
        switch self {
        case .classic: return Color(red: 0.59, green: 0.19, blue: 0.14)
        case .woodGrain: return Color(red: 0.42, green: 0.24, blue: 0.12)
        case .pixel: return Color(red: 0.16, green: 0.34, blue: 0.38)
        case .paperMap: return Color(red: 0.50, green: 0.26, blue: 0.14)
        case .nulltale: return Color(red: 0.34, green: 0.18, blue: 0.46)
        }
    }

    func backdropColors(for colorScheme: ColorScheme) -> [Color] {
        switch (self, colorScheme) {
        case (.classic, .dark):
            return [Color(red: 0.17, green: 0.13, blue: 0.11), Color(red: 0.08, green: 0.08, blue: 0.08)]
        case (.classic, _):
            return [Color(red: 0.98, green: 0.94, blue: 0.87), Color(red: 0.94, green: 0.91, blue: 0.85)]
        case (.woodGrain, .dark):
            return [Color(red: 0.15, green: 0.10, blue: 0.07), Color(red: 0.08, green: 0.05, blue: 0.04)]
        case (.woodGrain, _):
            return [Color(red: 0.96, green: 0.90, blue: 0.81), Color(red: 0.88, green: 0.78, blue: 0.64)]
        case (.pixel, .dark):
            return [Color(red: 0.09, green: 0.14, blue: 0.15), Color(red: 0.05, green: 0.08, blue: 0.09)]
        case (.pixel, _):
            return [Color(red: 0.88, green: 0.94, blue: 0.95), Color(red: 0.80, green: 0.88, blue: 0.90)]
        case (.paperMap, .dark):
            return [Color(red: 0.20, green: 0.14, blue: 0.09), Color(red: 0.10, green: 0.07, blue: 0.04)]
        case (.paperMap, _):
            return [Color(red: 0.96, green: 0.90, blue: 0.78), Color(red: 0.89, green: 0.80, blue: 0.64)]
        case (.nulltale, .dark):
            return [Color(red: 0.15, green: 0.10, blue: 0.19), Color(red: 0.07, green: 0.05, blue: 0.10)]
        case (.nulltale, _):
            return [Color(red: 0.93, green: 0.89, blue: 0.97), Color(red: 0.86, green: 0.80, blue: 0.93)]
        }
    }
}

enum PieceStyle: String, Codable, CaseIterable, Identifiable {
    case calligraphy
    case woodGrain = "wood-grain"
    case hanKai = "han-kai"
    case hanSimp = "han-simp"
    case hanSeal = "han-seal"
    case vi
    case both

    var id: String { rawValue }

    var title: String {
        switch self {
        case .calligraphy: return "Thư pháp (Mặc định)"
        case .woodGrain: return "Vân Gỗ"
        case .hanKai: return "Khải thư (Phồn thể)"
        case .hanSimp: return "Khải thư (Giản thể)"
        case .hanSeal: return "Thảo thư"
        case .vi: return "Tiếng Việt"
        case .both: return "Hán – Việt"
        }
    }
}
