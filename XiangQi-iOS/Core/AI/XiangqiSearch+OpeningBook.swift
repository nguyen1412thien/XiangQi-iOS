import Foundation

extension XiangqiSearch {
    func decodeMove(_ m: Int) -> Move {
        let from = m >> 7
        let to = m & 127
        return Move(fromR: from / 9, fromC: from % 9, toR: to / 9, toC: to % 9)
    }

    func legacyBookNotation(_ notation: String) -> String {
        let chars = Array(notation)
        guard chars.count == 4,
              let oldPiece = ["K": "G", "A": "S", "E": "T", "H": "M", "R": "X", "C": "P", "P": "B"][String(chars[0])],
              let oldDirection = ["=": "-", "+": ".", "-": "/"][String(chars[2])] else {
            return notation
        }
        return "\(oldPiece)\(chars[1])\(oldDirection)\(chars[3])"
    }

    func pickOpeningBookMove(_ board: [[Piece?]], side: Side, historyNotations: [String], useExpanded: Bool) -> Move? {
        guard historyNotations.count < 6 else { return nil }
        let key = historyNotations.map(legacyBookNotation).joined(separator: " ")
        var candidates = openingBook[key] ?? []
        if useExpanded, let exp = expandedBook[key] {
            candidates.append(contentsOf: exp)
        }
        guard !candidates.isEmpty else { return nil }
        let legal = XiangqiEngine.getLegalMoves(board, side: side)
        let matching = legal.filter {
            candidates.contains(legacyBookNotation(XiangqiEngine.toNotation(boardBefore: board, move: $0)))
        }
        return matching.randomElement()
    }

    static func boardKey(_ board: [[Piece?]], turn: Side) -> String {
        var s = turn.rawValue + ":"
        for r in 0..<10 {
            for c in 0..<9 {
                s += board[r][c]?.code ?? "."
            }
        }
        return s
    }
}
