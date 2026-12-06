import Foundation

public struct BoardSquare: Equatable, Hashable, Codable, Sendable {
    public let r: Int
    public let c: Int

    public init(r: Int, c: Int) {
        self.r = r
        self.c = c
    }
}

public struct Move: Equatable, Hashable, Codable, Sendable {
    public let fromR: Int
    public let fromC: Int
    public let toR: Int
    public let toC: Int

    public var from: BoardSquare { BoardSquare(r: fromR, c: fromC) }
    public var to: BoardSquare { BoardSquare(r: toR, c: toC) }

    public init(fromR: Int, fromC: Int, toR: Int, toC: Int) {
        self.fromR = fromR
        self.fromC = fromC
        self.toR = toR
        self.toC = toC
    }
}

public struct MoveRecord: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let move: Move
    public let side: Side
    public let notation: String
    public let captured: Piece?
    public let boardBefore: [[Piece?]]
    public let boardAfter: [[Piece?]]
    public let isCheck: Bool

    public init(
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
