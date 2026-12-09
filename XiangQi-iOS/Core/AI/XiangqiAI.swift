import Foundation
import XiangqiCore
import XiangqiEngine
import XiangqiLevels

final class XiangqiAI: @unchecked Sendable {
    static let shared = XiangqiAI()

    struct CandidateLine: Sendable {
        let move: Move
        let score: Int
        let pv: [Move]
    }

    struct Analysis: Sendable {
        let move: Move
        let score: Int
        let depth: Int
        let pv: [Move]
        let alternatives: [CandidateLine]
        var forcedWin: Bool { score >= 89_000 }
        var forcedLoss: Bool { score <= -89_000 }
    }

    struct MoveEvaluation: Sendable {
        let drop: Int
        let bestAnalysis: Analysis
        let actualScore: Int
        let actualPV: [Move]
        var fromBook: Bool = false
    }

    private let opponentEngine = XiangqiSearchEngine(ttMegabytes: 16)
    private let coachEngine = XiangqiSearchEngine(ttMegabytes: 32)
    private let coachSearchLock = NSLock()
    private let cacheLock = NSLock()
    private var cache: [UInt64: Analysis] = [:]
    private var cacheOrder: [UInt64] = []

    private init() {}

    func resetSession() {
        opponentEngine.newGame()
        coachEngine.newGame()
        cacheLock.lock()
        cache.removeAll()
        cacheOrder.removeAll()
        cacheLock.unlock()
    }

    func analyze(board: [[Piece?]], side: Side, recentHistory: [MoveRecord] = []) -> Analysis? {
        analyzeForCoach(board: board, side: side, recentHistory: recentHistory)
    }

    func analyzeForCoach(board: [[Piece?]], side: Side, recentHistory: [MoveRecord] = []) -> Analysis? {
        guard !Task.isCancelled else { return nil }
        let pos = Position(board: board, sideToMove: side)
        let key = pos.zobrist
        if let cached = cachedAnalysis(for: key) { return cached }

        let historyHashes = recentHistory.suffix(24).map {
            Position(board: $0.boardBefore, sideToMove: $0.side).zobrist
        }
        let limits = SearchLimits(
            depth: 18,
            nodes: nil,
            moveTimeMs: 5000,
            multiPV: 2,
            threads: 2,
            noiseCp: 0,
            allowAspiration: true,
            allowEarlyExit: true,
            earlyExitMinDepth: 9
        )
        coachSearchLock.lock()
        let info = coachEngine.search(pos, historyHashes: historyHashes, limits: limits)
        coachSearchLock.unlock()
        guard let info,
              !Task.isCancelled,
              let first = info.lines.first else {
            return nil
        }

        let alts = info.lines.dropFirst().map {
            CandidateLine(move: $0.move, score: $0.score.rawCP, pv: $0.pv)
        }
        let analysis = Analysis(
            move: first.move,
            score: first.score.rawCP,
            depth: info.depth,
            pv: first.pv,
            alternatives: alts
        )

        if analysis.depth > 0 {
            cacheLock.lock()
            if cacheOrder.count >= 24 {
                cache.removeValue(forKey: cacheOrder.removeFirst())
            }
            cache[key] = analysis
            cacheOrder.append(key)
            cacheLock.unlock()
        }
        return analysis
    }

    private func cachedAnalysis(for key: UInt64) -> Analysis? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return cache[key]
    }

    func chooseBestMove(
        board: [[Piece?]],
        aiSide: Side,
        level: Int,
        historyNotations: [String] = [],
        recentHistory: [MoveRecord] = []
    ) -> Move? {
        let pos = Position(board: board, sideToMove: aiSide)
        let historyHashes = recentHistory.suffix(24).map {
            Position(board: $0.boardBefore, sideToMove: $0.side).zobrist
        }
        return LevelProfile.chooseMove(
            engine: opponentEngine,
            pos: pos,
            historyHashes: historyHashes,
            historyNotations: historyNotations,
            level: level
        )
    }

    func evaluateMoveWithAnalysis(
        boardBefore: [[Piece?]],
        actualMove: Move,
        playerSide: Side,
        recentHistory: [MoveRecord] = []
    ) -> MoveEvaluation? {
        let legal = XiangqiEngine.getLegalMoves(boardBefore, side: playerSide)
        guard legal.contains(actualMove) else { return nil }

        let historyNotations = recentHistory.map(\.notation)
        if OpeningBook.isBookMove(boardBefore: boardBefore, move: actualMove, historyNotations: historyNotations) {
            let bookAnalysis = Analysis(move: actualMove, score: 0, depth: 0, pv: [actualMove], alternatives: [])
            return MoveEvaluation(drop: 0, bestAnalysis: bookAnalysis, actualScore: 0, actualPV: [actualMove], fromBook: true)
        }

        guard let bestAnalysis = analyzeForCoach(board: boardBefore, side: playerSide, recentHistory: recentHistory) else {
            return nil
        }
        if bestAnalysis.move == actualMove {
            return MoveEvaluation(
                drop: 0,
                bestAnalysis: bestAnalysis,
                actualScore: bestAnalysis.score,
                actualPV: bestAnalysis.pv
            )
        }
        if let alt = bestAnalysis.alternatives.first(where: { $0.move == actualMove }) {
            return MoveEvaluation(
                drop: max(0, bestAnalysis.score - alt.score),
                bestAnalysis: bestAnalysis,
                actualScore: alt.score,
                actualPV: alt.pv
            )
        }

        guard !Task.isCancelled else { return nil }
        let pos = Position(board: boardBefore, sideToMove: playerSide)
        let historyHashes = recentHistory.suffix(24).map {
            Position(board: $0.boardBefore, sideToMove: $0.side).zobrist
        }
        let evalDepth = max(4, bestAnalysis.depth - 2)
        coachSearchLock.lock()
        let line = coachEngine.evaluateSingleMove(pos, move: actualMove, historyHashes: historyHashes, depth: evalDepth, timeMs: 2000)
        coachSearchLock.unlock()
        guard let line else {
            return nil
        }
        let drop = max(0, bestAnalysis.score - line.score.rawCP)
        return MoveEvaluation(
            drop: drop,
            bestAnalysis: bestAnalysis,
            actualScore: line.score.rawCP,
            actualPV: line.pv
        )
    }

    func evaluateMoveQuality(
        boardBefore: [[Piece?]],
        actualMove: Move,
        playerSide: Side,
        historyNotations: [String] = []
    ) -> (drop: Int, bestMove: Move?) {
        if let eval = evaluateMoveWithAnalysis(boardBefore: boardBefore, actualMove: actualMove, playerSide: playerSide) {
            return (eval.drop, eval.bestAnalysis.move)
        }
        return (0, nil)
    }
}
