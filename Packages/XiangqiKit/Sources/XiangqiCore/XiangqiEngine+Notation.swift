import Foundation

extension XiangqiEngine {
    public static func colToNumber(_ c: Int, side: Side) -> Int {
        side == .red ? (9 - c) : (c + 1)
    }

    public static func toNotation(boardBefore: [[Piece?]], move: Move) -> String {
        guard let piece = boardBefore[move.fromR][move.fromC] else { return "" }
        let side = piece.side
        let fromCol = colToNumber(move.fromC, side: side)
        let toCol = colToNumber(move.toC, side: side)

        var prefix = "\(piece.wxfAbbr)\(fromCol)"
        if piece.type != .king {
            var sameColRows: [Int] = []
            for r in 0..<rows {
                if boardBefore[r][move.fromC] == piece {
                    sameColRows.append(r)
                }
            }
            if sameColRows.count > 1 {
                sameColRows.sort { side == .red ? $0 < $1 : $0 > $1 }
                guard let index = sameColRows.firstIndex(of: move.fromR) else { return "" }
                let marker = index == 0 ? "+" : (index == sameColRows.count - 1 ? "-" : "=")
                prefix = "\(marker)\(piece.wxfAbbr)"
            }
        }

        if move.fromR == move.toR {
            return "\(prefix)=\(toCol)"
        }

        let advancing = side == .red ? (move.toR < move.fromR) : (move.toR > move.fromR)
        let op = advancing ? "+" : "-"
        let straightPiece = [.rook, .cannon, .king, .pawn].contains(piece.type)
        let target = straightPiece ? abs(move.toR - move.fromR) : toCol
        return "\(prefix)\(op)\(target)"
    }

    public static func toFEN(_ board: [[Piece?]], turn: Side) -> String {
        var rowsOut: [String] = []
        for r in 0..<rows {
            var rowStr = ""
            var empty = 0
            for c in 0..<cols {
                if let p = board[r][c] {
                    if empty > 0 {
                        rowStr += "\(empty)"
                        empty = 0
                    }
                    let ch: String = switch p.type {
                    case .king: "K"
                    case .advisor: "A"
                    case .elephant: "B"
                    case .horse: "N"
                    case .rook: "R"
                    case .cannon: "C"
                    case .pawn: "P"
                    }
                    rowStr += p.side == .red ? ch : ch.lowercased()
                } else {
                    empty += 1
                }
            }
            if empty > 0 { rowStr += "\(empty)" }
            rowsOut.append(rowStr)
        }
        return "\(rowsOut.joined(separator: "/")) \(turn == .red ? "w" : "b") - - 0 1"
    }

    public static func detectOpening(history: [MoveRecord]) -> String {
        guard !history.isEmpty else { return "Chưa xác định" }
        let m1 = history[0].notation
        let m2 = history.count > 1 ? history[1].notation : ""

        if m1 == "C2=5" || m1 == "C8=5" {
            if m2 == "H8+7" || m2 == "H2+3" { return "Pháo đầu đối Bình phong mã" }
            if m2 == m1 { return "Thuận pháo (đối công mạnh)" }
            if (m1 == "C2=5" && m2 == "C8=5") || (m1 == "C8=5" && m2 == "C2=5") {
                return "Nghịch pháo"
            }
            return "Pháo đầu"
        }
        if m1 == "P3+1" || m1 == "P7+1" { return "Tiên nhân chỉ lộ" }
        if m1 == "E3+5" || m1 == "E7+5" { return "Phi tượng cuộc" }
        if m1 == "H2+3" || m1 == "H8+7" { return "Khởi mã cuộc" }
        return "Khai cuộc tự do"
    }
}
