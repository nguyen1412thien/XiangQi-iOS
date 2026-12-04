enum GameMode: String, Codable, CaseIterable, Identifiable {
    case ai
    case local
    case pvp

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ai: return "Đánh với máy"
        case .local: return "2 người chơi"
        case .pvp: return "Chơi bạn bè"
        }
    }

    var shortTitle: String {
        switch self {
        case .ai: return "AI"
        case .local: return "2P"
        case .pvp: return "PvP"
        }
    }

    var icon: String {
        switch self {
        case .ai: return "cpu"
        case .local: return "person.2"
        case .pvp: return "globe"
        }
    }
}
