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
        switch self {
        case .classic: return Color(red: 0.85, green: 0.65, blue: 0.32)
        case .pixel: return Color(red: 0.45, green: 0.78, blue: 0.85)
        case .paperMap: return Color(red: 0.78, green: 0.45, blue: 0.24)
        case .nulltale: return Color(red: 0.72, green: 0.45, blue: 0.90)
        case .woodGrain: return Color(red: 0.91, green: 0.70, blue: 0.43)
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
