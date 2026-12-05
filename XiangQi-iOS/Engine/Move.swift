import Foundation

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
