import Foundation
import SwiftUI

enum Side: String, Codable, Sendable, CaseIterable {
    case red = "r"
    case black = "b"

    var opposite: Side { self == .red ? .black : .red }
    var displayName: String { self == .red ? "Đỏ" : "Đen" }
}

enum PieceType: String, Codable, Sendable, CaseIterable {
    case king = "K"
    case advisor = "A"
    case elephant = "E"
    case horse = "H"
    case rook = "R"
    case cannon = "C"
    case pawn = "P"
}

struct Piece: Equatable, Hashable, Codable, Sendable {
    let side: Side
    let type: PieceType

    var code: String { side.rawValue + type.rawValue }

    var traditionalChar: String {
        switch (side, type) {
        case (.red, .king): return "帥"
        case (.red, .advisor): return "仕"
        case (.red, .elephant): return "相"
        case (.red, .horse): return "傌"
        case (.red, .rook): return "俥"
        case (.red, .cannon): return "砲"
        case (.red, .pawn): return "兵"
        case (.black, .king): return "將"
        case (.black, .advisor): return "士"
        case (.black, .elephant): return "象"
        case (.black, .horse): return "馬"
        case (.black, .rook): return "車"
        case (.black, .cannon): return "炮"
        case (.black, .pawn): return "卒"
        }
    }

    var simplifiedChar: String {
        switch (side, type) {
        case (.red, .king): return "帅"
        case (.red, .horse): return "马"
        case (.red, .rook): return "车"
        case (.red, .cannon): return "炮"
        case (.black, .king): return "将"
        case (.black, .horse): return "马"
        case (.black, .rook): return "车"
        default: return traditionalChar
        }
    }

    var vietnameseName: String {
        switch type {
        case .king: return "Tướng"
        case .advisor: return "Sĩ"
        case .elephant: return "Tượng"
        case .horse: return "Mã"
        case .rook: return "Xe"
        case .cannon: return "Pháo"
        case .pawn: return "Tốt"
        }
    }

    var vietnameseAbbr: String {
        switch type {
        case .king: return "G"
        case .advisor: return "S"
        case .elephant: return "T"
        case .horse: return "M"
        case .rook: return "X"
        case .cannon: return "P"
        case .pawn: return "B"
        }
    }

    var materialValue: Double {
        switch type {
        case .king: return 10000
        case .rook: return 9
        case .cannon: return 4.5
        case .horse: return 4
        case .elephant: return 2
        case .advisor: return 2
        case .pawn: return 1
        }
    }

    init?(code: String) {
        guard code.count == 2,
              let s = Side(rawValue: String(code.prefix(1))),
              let t = PieceType(rawValue: String(code.suffix(1))) else {
            return nil
        }
        self.side = s
        self.type = t
    }

    init(side: Side, type: PieceType) {
        self.side = side
        self.type = type
    }
}

struct BoardSquare: Equatable, Hashable, Codable, Sendable {
    let r: Int
    let c: Int
}

struct Move: Equatable, Hashable, Codable, Sendable {
    let fromR: Int
    let fromC: Int
    let toR: Int
    let toC: Int

    var from: BoardSquare { BoardSquare(r: fromR, c: fromC) }
    var to: BoardSquare { BoardSquare(r: toR, c: toC) }
}

struct MoveRecord: Identifiable, Codable, Sendable, Equatable {
    let id: UUID
    let move: Move
    let side: Side
    let notation: String
    let captured: Piece?
    let boardBefore: [[Piece?]]
    let boardAfter: [[Piece?]]
    let isCheck: Bool

    init(
        id: UUID = UUID(),
        move: Move,
        side: Side,
        notation: String,
        captured: Piece?,
        boardBefore: [[Piece?]],
        boardAfter: [[Piece?]],
        isCheck: Bool
    ) {
        self.id = id
        self.move = move
        self.side = side
        self.notation = notation
        self.captured = captured
        self.boardBefore = boardBefore
        self.boardAfter = boardAfter
        self.isCheck = isCheck
    }
}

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

enum VisualTheme: String, Codable, CaseIterable, Identifiable {
    case classic
    case pixel
    case paperMap = "paper-map"
    case nulltale
    case forest

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: return "Cổ điển (Gỗ 2D)"
        case .pixel: return "Đền Đá Cổ (Pixel)"
        case .paperMap: return "Bản Đồ Cổ (Giấy Da)"
        case .nulltale: return "Hầm Ngục Tối (Pixel)"
        case .forest: return "Rừng Cổ Tích (Pixel)"
        }
    }

    var soundProfile: SoundProfile {
        switch self {
        case .pixel, .nulltale: return .stone
        case .classic, .paperMap, .forest: return .wood
        }
    }

    var accentColor: Color {
        switch self {
        case .classic: return Color(red: 0.85, green: 0.65, blue: 0.32)
        case .pixel: return Color(red: 0.45, green: 0.78, blue: 0.85)
        case .paperMap: return Color(red: 0.78, green: 0.45, blue: 0.24)
        case .nulltale: return Color(red: 0.72, green: 0.45, blue: 0.90)
        case .forest: return Color(red: 0.48, green: 0.82, blue: 0.46)
        }
    }
}

enum PieceStyle: String, Codable, CaseIterable, Identifiable {
    case calligraphy
    case hanKai = "han-kai"
    case hanSimp = "han-simp"
    case hanSeal = "han-seal"
    case vi
    case both

    var id: String { rawValue }

    var title: String {
        switch self {
        case .calligraphy: return "Thư pháp (Mặc định)"
        case .hanKai: return "Khải thư (Phồn thể)"
        case .hanSimp: return "Khải thư (Giản thể)"
        case .hanSeal: return "Thảo thư"
        case .vi: return "Tiếng Việt"
        case .both: return "Hán – Việt"
        }
    }
}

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

enum SoundProfile: String, Sendable {
    case wood
    case stone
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

struct SavedGame: Identifiable, Codable {
    let id: UUID
    let name: String
    let date: Date
    let mode: GameMode
    let aiLevel: Int
    let playerSide: Side
    let turn: Side
    let board: [[Piece?]]
    let history: [MoveRecord]
}

struct ChatMessage: Identifiable, Equatable {
    enum Sender: Equatable {
        case user
        case coach
        case opponent
        case system
    }

    let id: UUID
    let sender: Sender
    let text: String
    let suggestedMove: Move?
    let timestamp: Date

    init(
        id: UUID = UUID(),
        sender: Sender,
        text: String,
        suggestedMove: Move? = nil,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.sender = sender
        self.text = text
        self.suggestedMove = suggestedMove
        self.timestamp = timestamp
    }
}
