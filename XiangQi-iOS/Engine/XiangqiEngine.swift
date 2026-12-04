import Foundation

enum XiangqiEngine {
    static let rows = 10
    static let cols = 9

    static func createInitialBoard() -> [[Piece?]] {
        var b = Array(repeating: Array<Piece?>(repeating: nil, count: cols), count: rows)
        b[0] = [
            Piece(side: .black, type: .rook),
            Piece(side: .black, type: .horse),
            Piece(side: .black, type: .elephant),
            Piece(side: .black, type: .advisor),
            Piece(side: .black, type: .king),
            Piece(side: .black, type: .advisor),
            Piece(side: .black, type: .elephant),
            Piece(side: .black, type: .horse),
            Piece(side: .black, type: .rook)
        ]
        b[2][1] = Piece(side: .black, type: .cannon)
        b[2][7] = Piece(side: .black, type: .cannon)
        for c in stride(from: 0, through: 8, by: 2) {
            b[3][c] = Piece(side: .black, type: .pawn)
            b[6][c] = Piece(side: .red, type: .pawn)
        }
        b[7][1] = Piece(side: .red, type: .cannon)
        b[7][7] = Piece(side: .red, type: .cannon)
        b[9] = [
            Piece(side: .red, type: .rook),
            Piece(side: .red, type: .horse),
            Piece(side: .red, type: .elephant),
            Piece(side: .red, type: .advisor),
            Piece(side: .red, type: .king),
            Piece(side: .red, type: .advisor),
            Piece(side: .red, type: .elephant),
            Piece(side: .red, type: .horse),
            Piece(side: .red, type: .rook)
        ]
        return b
    }

    static func inBounds(_ r: Int, _ c: Int) -> Bool {
        r >= 0 && r < rows && c >= 0 && c < cols
    }

    static func inPalace(_ r: Int, _ c: Int, side: Side) -> Bool {
        guard c >= 3 && c <= 5 else { return false }
        return side == .red ? (r >= 7 && r <= 9) : (r >= 0 && r <= 2)
    }

    static func getPseudoMovesForPiece(_ board: [[Piece?]], r: Int, c: Int) -> [Move] {
        guard let piece = board[r][c] else { return [] }
        let side = piece.side
        var moves: [Move] = []

        func addIfValid(_ tr: Int, _ tc: Int) {
            guard inBounds(tr, tc) else { return }
            if let target = board[tr][tc], target.side == side { return }
            moves.append(Move(fromR: r, fromC: c, toR: tr, toC: tc))
        }

        switch piece.type {
        case .king:
            for (dr, dc) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nr = r + dr, nc = c + dc
                if inPalace(nr, nc, side: side) { addIfValid(nr, nc) }
            }
        case .advisor:
            for (dr, dc) in [(1, 1), (1, -1), (-1, 1), (-1, -1)] {
                let nr = r + dr, nc = c + dc
                if inPalace(nr, nc, side: side) { addIfValid(nr, nc) }
            }
        case .elephant:
            for (dr, dc) in [(2, 2), (2, -2), (-2, 2), (-2, -2)] {
                let nr = r + dr, nc = c + dc
                guard inBounds(nr, nc) else { continue }
                if side == .red && nr < 5 { continue }
                if side == .black && nr > 4 { continue }
                let eyeR = r + dr / 2, eyeC = c + dc / 2
                if board[eyeR][eyeC] == nil { addIfValid(nr, nc) }
            }
        case .horse:
            let jumps = [
                (-2, -1, -1, 0), (-2, 1, -1, 0),
                (2, -1, 1, 0), (2, 1, 1, 0),
                (-1, -2, 0, -1), (1, -2, 0, -1),
                (-1, 2, 0, 1), (1, 2, 0, 1)
            ]
            for (dr, dc, legR, legC) in jumps {
                let lr = r + legR, lc = c + legC
                if inBounds(lr, lc), board[lr][lc] == nil {
                    addIfValid(r + dr, c + dc)
                }
            }
        case .rook:
            for (dr, dc) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                var nr = r + dr, nc = c + dc
                while inBounds(nr, nc) {
                    if let target = board[nr][nc] {
                        if target.side != side {
                            moves.append(Move(fromR: r, fromC: c, toR: nr, toC: nc))
                        }
                        break
                    } else {
                        moves.append(Move(fromR: r, fromC: c, toR: nr, toC: nc))
                    }
                    nr += dr
                    nc += dc
                }
            }
        case .cannon:
            for (dr, dc) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                var nr = r + dr, nc = c + dc
                var jumped = false
                while inBounds(nr, nc) {
                    if !jumped {
                        if board[nr][nc] == nil {
                            moves.append(Move(fromR: r, fromC: c, toR: nr, toC: nc))
                        } else {
                            jumped = true
                        }
                    } else {
                        if let target = board[nr][nc] {
                            if target.side != side {
                                moves.append(Move(fromR: r, fromC: c, toR: nr, toC: nc))
                            }
                            break
                        }
                    }
                    nr += dr
                    nc += dc
                }
            }
        case .pawn:
            let forward = side == .red ? -1 : 1
            addIfValid(r + forward, c)
            let crossedRiver = side == .red ? (r <= 4) : (r >= 5)
            if crossedRiver {
                addIfValid(r, c - 1)
                addIfValid(r, c + 1)
            }
        }

        return moves
    }

    static func findKing(_ board: [[Piece?]], side: Side) -> BoardSquare? {
        for r in 0..<rows {
            for c in 3...5 {
                if let p = board[r][c], p.side == side && p.type == .king {
                    return BoardSquare(r: r, c: c)
                }
            }
        }
        return nil
    }

    static func kingsFacing(_ board: [[Piece?]]) -> Bool {
        guard let rk = findKing(board, side: .red),
              let bk = findKing(board, side: .black),
              rk.c == bk.c else {
            return false
        }
        for r in (bk.r + 1)..<rk.r {
            if board[r][rk.c] != nil { return false }
        }
        return true
    }

    static func isInCheck(_ board: [[Piece?]], side: Side) -> Bool {
        if kingsFacing(board) { return true }
        guard let king = findKing(board, side: side) else { return true }
        let opp = side.opposite

        for r in 0..<rows {
            for c in 0..<cols {
                if let p = board[r][c], p.side == opp {
                    for m in getPseudoMovesForPiece(board, r: r, c: c) {
                        if m.toR == king.r && m.toC == king.c { return true }
                    }
                }
            }
        }
        return false
    }

    static func applyMove(_ board: [[Piece?]], move: Move) -> [[Piece?]] {
        var next = board
        next[move.toR][move.toC] = next[move.fromR][move.fromC]
        next[move.fromR][move.fromC] = nil
        return next
    }

    static func getLegalMoves(_ board: [[Piece?]], side: Side) -> [Move] {
        var legal: [Move] = []
        for r in 0..<rows {
            for c in 0..<cols {
                if let p = board[r][c], p.side == side {
                    for m in getPseudoMovesForPiece(board, r: r, c: c) {
                        let next = applyMove(board, move: m)
                        if !isInCheck(next, side: side) {
                            legal.append(m)
                        }
                    }
                }
            }
        }
        return legal
    }

    static func hasLegalMove(_ board: [[Piece?]], side: Side) -> Bool {
        for r in 0..<rows {
            for c in 0..<cols where board[r][c]?.side == side {
                if getPseudoMovesForPiece(board, r: r, c: c).contains(where: { move in
                    !isInCheck(applyMove(board, move: move), side: side)
                }) {
                    return true
                }
            }
        }
        return false
    }

    static func getLegalMovesForSquare(_ board: [[Piece?]], r: Int, c: Int) -> [Move] {
        guard let p = board[r][c] else { return [] }
        return getPseudoMovesForPiece(board, r: r, c: c).filter { m in
            let next = applyMove(board, move: m)
            return !isInCheck(next, side: p.side)
        }
    }

    static func colToNumber(_ c: Int, side: Side) -> Int {
        side == .red ? (9 - c) : (c + 1)
    }

    static func toNotation(boardBefore: [[Piece?]], move: Move, redFileOrder: Bool = false) -> String {
        guard let piece = boardBefore[move.fromR][move.fromC] else { return "" }
        let side = piece.side
        let fromCol = redFileOrder ? move.fromC + 1 : colToNumber(move.fromC, side: side)
        let toCol = redFileOrder ? move.toC + 1 : colToNumber(move.toC, side: side)

        var prefix = "\(piece.vietnameseAbbr)\(fromCol)"
        if [.rook, .horse, .cannon, .pawn].contains(piece.type) {
            var sameColRows: [Int] = []
            for r in 0..<rows {
                if boardBefore[r][move.fromC] == piece {
                    sameColRows.append(r)
                }
            }
            if sameColRows.count == 2 {
                let isFirst = side == .red
                    ? (move.fromR == sameColRows.min())
                    : (move.fromR == sameColRows.max())
                prefix = "\(piece.vietnameseAbbr)\(isFirst ? "t" : "s")"
            }
        }

        if move.fromR == move.toR {
            return "\(prefix)-\(toCol)"
        }

        let advancing = side == .red ? (move.toR < move.fromR) : (move.toR > move.fromR)
        let op = advancing ? "." : "/"
        let straightPiece = [.rook, .cannon, .king, .pawn].contains(piece.type)
        let target = straightPiece ? abs(move.toR - move.fromR) : toCol
        return "\(prefix)\(op)\(target)"
    }

    static func toFEN(_ board: [[Piece?]], turn: Side) -> String {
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

    static func detectOpening(history: [MoveRecord]) -> String {
        guard !history.isEmpty else { return "Chưa xác định" }
        let m1 = history[0].notation
        let m2 = history.count > 1 ? history[1].notation : ""

        if m1 == "P2-5" || m1 == "P8-5" {
            if m2 == "M8.7" || m2 == "M2.3" { return "Pháo đầu đối Bình phong mã" }
            if m2 == m1 { return "Thuận pháo (đối công mạnh)" }
            if (m1 == "P2-5" && m2 == "P8-5") || (m1 == "P8-5" && m2 == "P2-5") {
                return "Nghịch pháo"
            }
            return "Pháo đầu"
        }
        if m1 == "B3.1" || m1 == "B7.1" { return "Tiên nhân chỉ lộ" }
        if m1 == "T3.5" || m1 == "T7.5" { return "Phi tượng cuộc" }
        if m1 == "M2.3" || m1 == "M8.7" { return "Khởi mã cuộc" }
        return "Khai cuộc tự do"
    }
}
