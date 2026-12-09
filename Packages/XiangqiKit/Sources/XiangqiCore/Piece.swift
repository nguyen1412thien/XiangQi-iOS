public enum Side: String, Codable, Sendable, CaseIterable {
    case red = "r"
    case black = "b"

    public var opposite: Side { self == .red ? .black : .red }
    public var displayName: String { self == .red ? "Đỏ" : "Đen" }
}

public enum PieceType: String, Codable, Sendable, CaseIterable {
    case king = "K"
    case advisor = "A"
    case elephant = "E"
    case horse = "H"
    case rook = "R"
    case cannon = "C"
    case pawn = "P"
}

public struct Piece: Equatable, Hashable, Codable, Sendable {
    public let side: Side
    public let type: PieceType

    public var code: String { side.rawValue + type.rawValue }

    public var traditionalChar: String {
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

    public var simplifiedChar: String {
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

    public var vietnameseName: String {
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

    public var wxfAbbr: String {
        switch type {
        case .king: return "K"
        case .advisor: return "A"
        case .elephant: return "E"
        case .horse: return "H"
        case .rook: return "R"
        case .cannon: return "C"
        case .pawn: return "P"
        }
    }

    public var materialValue: Double {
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

    public init?(code: String) {
        guard code.count == 2,
              let s = Side(rawValue: String(code.prefix(1))),
              let t = PieceType(rawValue: String(code.suffix(1))) else {
            return nil
        }
        self.side = s
        self.type = t
    }

    public init(side: Side, type: PieceType) {
        self.side = side
        self.type = type
    }
}
