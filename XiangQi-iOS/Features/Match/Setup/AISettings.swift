enum SidePreference: String, Codable, CaseIterable, Identifiable {
    case random
    case red = "r"
    case black = "b"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .random: return "Ngẫu nhiên"
        case .red: return "Đỏ (Đi trước)"
        case .black: return "Đen (Đi sau)"
        }
    }
}

struct AILevelInfo {
    static let names: [Int: String] = [
        1: "1 — Tân Thủ",
        2: "2 — Nhập Môn",
        3: "3 — Sơ Cấp",
        4: "4 — Trung Cấp",
        5: "5 — Khá",
        6: "6 — Cao Thủ",
        7: "7 — Kiện Tướng",
        8: "8 — Đại Sư",
        9: "9 — Đặc Cấp",
        10: "10 — Chí Tôn"
    ]

    static func title(for level: Int) -> String {
        names[level] ?? "Cấp \(level)"
    }
}
