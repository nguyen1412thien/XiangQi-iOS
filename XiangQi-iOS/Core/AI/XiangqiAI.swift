import Foundation

struct XiangqiAI: Sendable {
    static let shared = XiangqiAI()

    struct Analysis: Sendable {
        let move: Move
        let score: Double
        let depth: Int
        var forcedWin: Bool { score >= 89_900 }
        var forcedLoss: Bool { score <= -89_900 }
    }

    func analyze(board: [[Piece?]], side: Side, recentHistory: [MoveRecord] = []) -> Analysis? {
        let recentPositions = recentHistory.suffix(12).map {
            XiangqiSearch.boardKey($0.boardBefore, turn: $0.side)
        }
        return XiangqiSearch().search(
            board: board, aiSide: side, level: 10, recentPositions: recentPositions, forCoach: true
        )
    }

    func chooseBestMove(
        board: [[Piece?]],
        aiSide: Side,
        level: Int,
        historyNotations: [String] = [],
        recentHistory: [MoveRecord] = []
    ) -> Move? {
        let recentPositions = recentHistory.suffix(12).map {
            XiangqiSearch.boardKey($0.boardBefore, turn: $0.side)
        }
        return XiangqiSearch().search(
            board: board, aiSide: aiSide, level: level,
            historyNotations: historyNotations, recentPositions: recentPositions
        )?.move
    }

    func evaluateMoveQuality(
        boardBefore: [[Piece?]],
        actualMove: Move,
        playerSide: Side,
        historyNotations: [String] = []
    ) -> (drop: Int, bestMove: Move?) {
        XiangqiSearch().evaluateMoveQuality(
            boardBefore: boardBefore, actualMove: actualMove,
            playerSide: playerSide, historyNotations: historyNotations
        )
    }
}
