import Foundation
import XiangqiCore

public enum OpeningBook {
    public static let mainBook: [String: [String]] = [
        "": ["P2-5", "P8-5", "B3.1", "B7.1", "T3.5", "M2.3"],
        "P2-5": ["M8.7", "M2.3", "P8-5", "P2-5"],
        "P8-5": ["M2.3", "M8.7", "P2-5", "P8-5"],
        "B3.1": ["P8-5", "B7.1", "T3.5", "M8.7"],
        "B7.1": ["P2-5", "B3.1", "T7.5", "M2.3"],
        "T3.5": ["P8-5", "M8.7", "B7.1"],
        "T7.5": ["P2-5", "M2.3", "B3.1"],
        "M2.3": ["B7.1", "P8-5", "M8.7"],
        "M8.7": ["B3.1", "P2-5", "M2.3"],
        "P2-5 M8.7": ["M2.3", "X1-2", "B3.1", "B7.1"],
        "P8-5 M2.3": ["M8.7", "X9-8", "B7.1", "B3.1"],
        "P2-5 P8-5": ["M2.3", "M8.7", "X1-2"],
        "P8-5 P2-5": ["M8.7", "M2.3", "X9-8"],
        "P2-5 M8.7 M2.3": ["X9-8", "B7.1", "M2.3", "B3.1"],
        "P8-5 M2.3 M8.7": ["X1-2", "B3.1", "M8.7", "B7.1"],
        "P2-5 M8.7 X1-2": ["X9-8", "M2.3", "B7.1"],
        "P8-5 M2.3 X9-8": ["X1-2", "M8.7", "B3.1"]
    ]

    public static let expandedBook: [String: [String]] = [
        "P2-5 M8.7 M2.3 B7.1": ["X1-2", "B7.1", "M8.7"],
        "P2-5 M8.7 M2.3 M2.3": ["X1-2", "B3.1", "B7.1"],
        "P8-5 M2.3 M8.7 B3.1": ["X9-8", "B3.1", "M2.3"],
        "P8-5 M2.3 M8.7 M8.7": ["X9-8", "B7.1", "B3.1"],
        "P2-5 M8.7 X1-2 X9-8": ["M2.3", "B7.1", "B3.1"],
        "P8-5 M2.3 X9-8 X1-2": ["M8.7", "B3.1", "B7.1"],
        "P2-5 M8.7 M2.3 B7.1 X1-2": ["X9-8", "P8-9", "M2.3"],
        "P8-5 M2.3 M8.7 B3.1 X9-8": ["X1-2", "P2-1", "M8.7"],
        "B3.1 P8-5": ["M2.3", "T3.5", "M8.7"],
        "B7.1 P2-5": ["M8.7", "T7.5", "M2.3"],
        "T3.5 P8-5": ["M2.3", "S4.5", "M8.7"],
        "T7.5 P2-5": ["M8.7", "S6.5", "M2.3"]
    ]

    public static func legacyBookNotation(_ notation: String) -> String {
        let chars = Array(notation)
        guard chars.count == 4,
              let oldPiece = ["K": "G", "A": "S", "E": "T", "H": "M", "R": "X", "C": "P", "P": "B"][String(chars[0])],
              let oldDirection = ["=": "-", "+": ".", "-": "/"][String(chars[2])] else {
            return notation
        }
        return "\(oldPiece)\(chars[1])\(oldDirection)\(chars[3])"
    }

    public static func isBookMove(boardBefore: [[Piece?]], move: Move, historyNotations: [String]) -> Bool {
        guard historyNotations.count <= 3 else { return false }
        let key = historyNotations.map(legacyBookNotation).joined(separator: " ")
        let actualNote = legacyBookNotation(XiangqiEngine.toNotation(boardBefore: boardBefore, move: move))
        return mainBook[key]?.contains(actualNote) == true
    }

    public static func pickMove(board: [[Piece?]], side: Side, historyNotations: [String], useExpanded: Bool) -> Move? {
        guard historyNotations.count < 6 else { return nil }
        let key = historyNotations.map(legacyBookNotation).joined(separator: " ")
        var candidates = mainBook[key] ?? []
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
}
