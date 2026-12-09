import Foundation
import XiangqiCore

private final class SearchWorker: @unchecked Sendable {
    static let maxPly = 64
    static let maxMovesPerPly = 128
    static let mateScore = 90_000
    static let inf = 200_000
    static let seeVal = [0, 10000, 200, 200, 400, 900, 460, 100]

    let tt: TranspositionTable
    let evaluator: any Evaluator
    let nnueEvaluator: NNUEEvaluator?
    let nnueStack: NNUEEvaluator.AccumulatorStack

    var moveBuf = [Int32](repeating: 0, count: 66 * 128)
    var scoreBuf = [Int](repeating: 0, count: 66 * 128)
    var pvTable = [Int32](repeating: 0, count: 66 * 66)
    var pvLength = [Int](repeating: 0, count: 66)

    var killers = [Int32](repeating: 0, count: 66 * 2)
    var historyTable = [Int](repeating: 0, count: 2 * 8100)
    var counterMoves = [Int32](repeating: 0, count: 2 * 8100)

    var repStack = [UInt64](repeating: 0, count: 512)
    var repCheckStack = [Bool](repeating: false, count: 512)
    var repBase = 0

    var nodes: UInt64 = 0
    var nodeLimit: UInt64?
    var deadlineMs: UInt64 = .max
    var aborted = false
    let externalStop: @Sendable () -> Bool

    init(tt: TranspositionTable, evaluator: any Evaluator, externalStop: @escaping @Sendable () -> Bool) {
        self.tt = tt
        self.evaluator = evaluator
        if let nnue = evaluator as? NNUEEvaluator, nnue.isLoaded {
            self.nnueEvaluator = nnue
            self.nnueStack = NNUEEvaluator.AccumulatorStack(capacity: Self.maxPly + 6)
        } else {
            self.nnueEvaluator = nil
            self.nnueStack = NNUEEvaluator.AccumulatorStack(capacity: 1)
        }
        self.externalStop = externalStop
    }

    @inline(__always)
    func initNNUERoot(_ pos: Position) {
        nnueEvaluator?.refreshAccumulator(nnueStack, ply: 0, pos: pos)
    }

    @inline(__always)
    func pushNNUEMove(from srcPly: Int, to dstPly: Int, posAfterMove: Position, fromSq: Int, toSq: Int, movedCode: Int, capturedCode: Int) {
        nnueEvaluator?.pushMove(nnueStack, from: srcPly, to: dstPly, posAfterMove: posAfterMove, fromSq: fromSq, toSq: toSq, movedCode: movedCode, capturedCode: capturedCode)
    }

    @inline(__always)
    func pushNNUENull(from srcPly: Int, to dstPly: Int) {
        nnueEvaluator?.copyAccumulator(nnueStack, from: srcPly, to: dstPly)
    }

    @inline(__always)
    func eval(_ pos: Position, ply: Int) -> Int {
        if let nnue = nnueEvaluator {
            return nnue.evaluate(sideToMove: pos.sideToMove, stack: nnueStack, ply: ply)
        }
        return evaluator.evaluate(pos)
    }

    func prepare(historyHashes: [UInt64], rootHash: UInt64) {
        for i in 0..<killers.count { killers[i] = 0 }
        for i in 0..<historyTable.count { historyTable[i] >>= 1 }
        var kept = Array(historyHashes.suffix(256))
        if kept.last == rootHash {
            kept.removeLast()
        }
        repBase = kept.count
        for (i, h) in kept.enumerated() {
            repStack[i] = h
            repCheckStack[i] = false
        }
        repStack[repBase] = rootHash
        repCheckStack[repBase] = false
        nodes = 0
        aborted = false
    }

    func resetTables() {
        for i in 0..<killers.count { killers[i] = 0 }
        for i in 0..<historyTable.count { historyTable[i] = 0 }
        for i in 0..<counterMoves.count { counterMoves[i] = 0 }
    }

    @inline(__always)
    static func nowMs() -> UInt64 {
        DispatchTime.now().uptimeNanoseconds / 1_000_000
    }

    @inline(__always)
    func checkStop() -> Bool {
        nodes += 1
        if let limit = nodeLimit, nodes >= limit {
            aborted = true
            return true
        }
        if (nodes & 1023) == 0 {
            if Self.nowMs() >= deadlineMs || Task.isCancelled || externalStop() {
                aborted = true
            }
        }
        return aborted
    }

    @inline(__always)
    func mateAdjusted(_ score: Int, offset: Int) -> Int {
        if score >= Self.mateScore - 500 { return score + offset }
        if score <= -Self.mateScore + 500 { return score - offset }
        return score
    }

    @inline(__always)
    func updatePV(ply: Int, move: Int32) {
        let row = ply * 66
        let nextRow = (ply + 1) * 66
        pvTable[row] = move
        let childLen = min(pvLength[ply + 1], 64 - ply)
        for i in 0..<childLen {
            pvTable[row + 1 + i] = pvTable[nextRow + i]
        }
        pvLength[ply] = childLen + 1
    }

    func extractValidatedPV(pos: Position, rootMove: Int32, maxCount: Int = 8) -> [Move] {
        var cur = pos
        var out: [Move] = []
        var candidates: [Int32] = [rootMove]
        let len = min(pvLength[1], maxCount - 1)
        for i in 0..<len {
            let m = pvTable[66 + i]
            if m == 0 { break }
            candidates.append(m)
        }
        var tempBuf = [Int32](repeating: 0, count: 128)
        for packed in candidates {
            let cnt = cur.generatePseudoMoves(into: &tempBuf, startOffset: 0, capturesOnly: false)
            var isLegal = false
            let mover = cur.sideToMove
            for j in 0..<cnt where tempBuf[j] == packed {
                let u = cur.makeMove(packed)
                let ok = !cur.isKingAttacked(mover)
                cur.unmakeMove(packed, u)
                if ok { isLegal = true; break }
            }
            guard isLegal else { break }
            out.append(Position.unpackMove(packed))
            _ = cur.makeMove(packed)
        }
        return out
    }

    /// Static Exchange Evaluation on target square for a capture move.
    func see(_ pos: Position, move: Int32) -> Int {
        let m = Int(move)
        let from = m >> 7
        let to = m & 127
        let target = pos.sq[to]
        guard target != 0 else { return 0 }
        let mover = pos.sq[from]
        let targetPt = Int(target <= 7 ? target : target - 7)
        let moverPt = Int(mover <= 7 ? mover : mover - 7)
        if Self.seeVal[targetPt] >= Self.seeVal[moverPt] {
            return Self.seeVal[targetPt] - Self.seeVal[moverPt]
        }

        // Simulate capture sequence with smallest attacker heuristic
        var gain = [Int](repeating: 0, count: 16)
        var d = 0
        gain[0] = Self.seeVal[targetPt]
        var occupied = [Bool](repeating: false, count: 90)
        for i in 0..<90 where pos.sq[i] != 0 { occupied[i] = true }
        occupied[from] = false

        var side = pos.sideToMove.opposite
        var currentVal = Self.seeVal[moverPt]
        let tr = to / 9
        let tc = to % 9

        while d < 15 {
            d += 1
            gain[d] = currentVal - gain[d - 1]
            if max(-gain[d - 1], gain[d]) < 0 { break }

            // Find least valuable attacker for `side` to `to`
            var bestSq = -1
            var bestVal = Int.max
            let startIdx = side == .red ? 0 : 16
            let endIdx = startIdx + (side == .red ? pos.pieceCount.0 : pos.pieceCount.1)
            for idx in startIdx..<endIdx {
                let s = pos.pieceSq[idx]
                if !occupied[s] { continue }
                let p = pos.sq[s]
                let pt = Int(p <= 7 ? p : p - 7)
                let val = Self.seeVal[pt]
                if val >= bestVal { continue }
                if canAttackSquare(pos: pos, occupied: occupied, from: s, toR: tr, toC: tc, pt: pt, isRed: side == .red) {
                    bestVal = val
                    bestSq = s
                }
            }
            if bestSq < 0 { break }
            occupied[bestSq] = false
            currentVal = bestVal
            side = side.opposite
        }

        while d > 1 {
            d -= 1
            gain[d - 1] = -max(-gain[d - 1], gain[d])
        }
        return gain[0]
    }

    private func canAttackSquare(pos: Position, occupied: [Bool], from: Int, toR: Int, toC: Int, pt: Int, isRed: Bool) -> Bool {
        let r = from / 9
        let c = from % 9
        let dr = toR - r
        let dc = toC - c
        switch pt {
        case 7: // Pawn
            if isRed {
                return (dr == -1 && dc == 0) || (r <= 4 && dr == 0 && abs(dc) == 1)
            } else {
                return (dr == 1 && dc == 0) || (r >= 5 && dr == 0 && abs(dc) == 1)
            }
        case 2: // Advisor
            return abs(dr) == 1 && abs(dc) == 1 && XiangqiEngine.inPalace(toR, toC, side: isRed ? .red : .black)
        case 3: // Elephant
            if abs(dr) != 2 || abs(dc) != 2 { return false }
            if isRed && toR < 5 { return false }
            if !isRed && toR > 4 { return false }
            return !occupied[(r + dr / 2) * 9 + (c + dc / 2)]
        case 4: // Horse
            if !((abs(dr) == 2 && abs(dc) == 1) || (abs(dr) == 1 && abs(dc) == 2)) { return false }
            let lr = r + (abs(dr) == 2 ? dr / 2 : 0)
            let lc = c + (abs(dc) == 2 ? dc / 2 : 0)
            return !occupied[lr * 9 + lc]
        case 5: // Rook
            if dr != 0 && dc != 0 { return false }
            let sr = dr == 0 ? 0 : (dr > 0 ? 1 : -1)
            let sc = dc == 0 ? 0 : (dc > 0 ? 1 : -1)
            var nr = r + sr, nc = c + sc
            while nr != toR || nc != toC {
                if occupied[nr * 9 + nc] { return false }
                nr += sr; nc += sc
            }
            return true
        case 6: // Cannon
            if dr != 0 && dc != 0 { return false }
            let sr = dr == 0 ? 0 : (dr > 0 ? 1 : -1)
            let sc = dc == 0 ? 0 : (dc > 0 ? 1 : -1)
            var nr = r + sr, nc = c + sc
            var screens = 0
            while nr != toR || nc != toC {
                if occupied[nr * 9 + nc] { screens += 1 }
                nr += sr; nc += sc
            }
            return screens == 1
        case 1: // King
            return (abs(dr) + abs(dc) == 1) && XiangqiEngine.inPalace(toR, toC, side: isRed ? .red : .black)
        default:
            return false
        }
    }

    @inline(__always)
    func attackingPieceCount(_ pos: Position, side: Side) -> Int {
        let startIdx = side == .red ? 0 : 16
        let endIdx = startIdx + (side == .red ? pos.pieceCount.0 : pos.pieceCount.1)
        var cnt = 0
        for idx in startIdx..<endIdx {
            let p = pos.sq[pos.pieceSq[idx]]
            let pt = p <= 7 ? p : (p - 7)
            if pt == 4 || pt == 5 || pt == 6 { cnt += 1 }
        }
        return cnt
    }

    func scoreMoves(
        _ pos: Position,
        startOffset: Int,
        count: Int,
        ply: Int,
        ttBestMove: Int32,
        counterMove: Int32
    ) {
        let sideIdx = pos.sideToMove == .red ? 0 : 1
        let k1 = killers[ply * 2]
        let k2 = killers[ply * 2 + 1]
        let histBase = sideIdx * 8100

        for i in 0..<count {
            let m = moveBuf[startOffset + i]
            if m == ttBestMove {
                scoreBuf[startOffset + i] = 1_000_000
                continue
            }
            let to = Int(m & 127)
            let cap = pos.sq[to]
            if cap != 0 {
                let s = see(pos, move: m)
                let capPt = Int(cap <= 7 ? cap : cap - 7)
                let atk = pos.sq[Int(m >> 7)]
                let atkPt = Int(atk <= 7 ? atk : atk - 7)
                let mvv = Self.seeVal[capPt] * 10 - Self.seeVal[atkPt]
                scoreBuf[startOffset + i] = s >= 0 ? (100_000 + mvv) : (50_000 + s)
                continue
            }
            if m == k1 { scoreBuf[startOffset + i] = 80_000; continue }
            if m == k2 { scoreBuf[startOffset + i] = 70_000; continue }
            if counterMove != 0 && m == counterMove { scoreBuf[startOffset + i] = 65_000; continue }
            scoreBuf[startOffset + i] = historyTable[histBase + Int(m >> 7) * 90 + to]
        }
    }

    @inline(__always)
    func pickNextMove(startOffset: Int, count: Int, at index: Int) -> Int32 {
        var best = index
        var bestScore = scoreBuf[startOffset + index]
        for candidate in (index + 1)..<count {
            let s = scoreBuf[startOffset + candidate]
            if s > bestScore {
                best = candidate
                bestScore = s
            }
        }
        if best != index {
            moveBuf.swapAt(startOffset + index, startOffset + best)
            scoreBuf.swapAt(startOffset + index, startOffset + best)
        }
        return moveBuf[startOffset + index]
    }

    func quiescence(_ pos: inout Position, alpha: Int, beta: Int, qPly: Int, ply: Int) -> Int {
        if checkStop() { return 0 }

        let mover = pos.sideToMove
        let opp = mover.opposite
        let inCheck = pos.isKingAttacked(mover)

        var alpha = alpha
        var standPat = -Self.inf
        if !inCheck {
            standPat = eval(pos, ply: ply)
            if qPly >= 8 || ply >= Self.maxPly { return standPat }
            if standPat >= beta { return beta }
            if standPat > alpha { alpha = standPat }
        } else if qPly >= 12 || ply >= Self.maxPly {
            return eval(pos, ply: ply)
        }

        let includeChecks = inCheck || qPly < 3
        let offset = ply * Self.maxMovesPerPly
        let count = pos.generatePseudoMoves(into: &moveBuf, startOffset: offset, capturesOnly: !includeChecks)
        scoreMoves(pos, startOffset: offset, count: count, ply: ply, ttBestMove: 0, counterMove: 0)

        let deltaMargin = 300
        var legalCount = 0

        for index in 0..<count {
            let move = pickNextMove(startOffset: offset, count: count, at: index)
            let fromSq = Int(move >> 7)
            let toSq = Int(move & 127)
            let movedCode = Int(pos.sq[fromSq])
            let cap = pos.sq[toSq]
            let isCapture = cap != 0

            if !inCheck && isCapture {
                if !includeChecks {
                    let capPt = Int(cap <= 7 ? cap : cap - 7)
                    if standPat + Self.seeVal[capPt] + deltaMargin < alpha {
                        continue
                    }
                }
                if see(pos, move: move) < 0 {
                    continue
                }
            }

            let undo = pos.makeMove(move)
            if pos.isKingAttacked(mover) {
                pos.unmakeMove(move, undo)
                continue
            }
            legalCount += 1
            if !inCheck && !isCapture && !pos.isKingAttacked(opp) {
                pos.unmakeMove(move, undo)
                continue
            }
            pushNNUEMove(from: ply, to: ply + 1, posAfterMove: pos, fromSq: fromSq, toSq: toSq, movedCode: movedCode, capturedCode: Int(cap))
            let score = -quiescence(&pos, alpha: -beta, beta: -alpha, qPly: qPly + 1, ply: ply + 1)
            pos.unmakeMove(move, undo)
            if aborted { return 0 }
            if score >= beta { return beta }
            if score > alpha { alpha = score }
        }
        if inCheck && legalCount == 0 {
            return -Self.mateScore + ply
        }
        return alpha
    }

    func repetitionScore(ply: Int, currentHash: UInt64) -> Int? {
        let curIdx = repBase + ply
        var i = curIdx - 2
        while i >= 0 {
            if repStack[i] == currentHash {
                // Distinguish perpetual check from draw in Xiangqi.
                // Moves by side-to-move at `curIdx` entered indices i+1, i+3, ..., curIdx-1.
                // Moves by opponent entered indices i+2, i+4, ..., curIdx.
                var moverAllChecks = true
                var oppAllChecks = true
                var idx = i + 1
                while idx <= curIdx {
                    if ((idx - i) & 1) == 1 {
                        if !repCheckStack[idx] { moverAllChecks = false }
                    } else {
                        if !repCheckStack[idx] { oppAllChecks = false }
                    }
                    idx += 1
                }
                if moverAllChecks && !oppAllChecks {
                    return -Self.mateScore + 500 + ply
                }
                if oppAllChecks && !moverAllChecks {
                    return Self.mateScore - 500 - ply
                }
                return 0
            }
            i -= 2
        }
        return nil
    }

    func negamax(
        _ pos: inout Position,
        depth: Int,
        alpha: Int,
        beta: Int,
        ply: Int,
        allowNull: Bool,
        prevMove: Int32
    ) -> Int {
        if checkStop() { return 0 }
        pvLength[ply] = 0

        if ply > 0, let rep = repetitionScore(ply: ply, currentHash: pos.zobrist) {
            return rep
        }
        if ply >= Self.maxPly {
            return eval(pos, ply: ply)
        }

        let mover = pos.sideToMove
        let opp = mover.opposite
        let inCheck = pos.isKingAttacked(mover)
        var depth = depth
        if inCheck && depth < 14 && ply < 32 { depth += 1 }
        if depth <= 0 {
            return quiescence(&pos, alpha: alpha, beta: beta, qPly: 0, ply: ply)
        }

        let isPV = beta - alpha > 1
        let ttRes = tt.probe(key: pos.zobrist)
        let ttBestMove = ttRes.hit ? ttRes.move : 0
        if ttRes.hit && !isPV && ttRes.depth >= depth {
            let s = mateAdjusted(ttRes.score, offset: -ply)
            if ttRes.flag == .exact || (ttRes.flag == .lower && s >= beta) || (ttRes.flag == .upper && s <= alpha) {
                return s
            }
        }

        // Internal Iterative Reduction (IIR)
        if !inCheck && depth >= 4 && ttBestMove == 0 {
            depth -= 1
        }

        let staticEval: Int
        if inCheck {
            staticEval = 0
        } else if let cachedEval = ttRes.staticEval {
            staticEval = cachedEval
        } else {
            staticEval = eval(pos, ply: ply)
        }

        // Reverse Futility Pruning (RFP)
        if !inCheck && !isPV && depth <= 3 && abs(beta) < Self.mateScore - 500 {
            let rfpMargin = 180 * depth
            if staticEval - rfpMargin >= beta {
                return staticEval - rfpMargin
            }
        }

        // Null Move Pruning (safe in endgame: require >= 2 attacking pieces)
        if allowNull && !inCheck && !isPV && depth >= 3 && staticEval >= beta && attackingPieceCount(pos, side: mover) >= 2 {
            let reduction = depth >= 6 ? 3 : 2
            let prevZ = pos.makeNullMove()
            repStack[repBase + ply + 1] = pos.zobrist
            repCheckStack[repBase + ply + 1] = false
            pushNNUENull(from: ply, to: ply + 1)
            let score = -negamax(&pos, depth: depth - 1 - reduction, alpha: -beta, beta: -beta + 1, ply: ply + 1, allowNull: false, prevMove: 0)
            pos.unmakeNullMove(prevZ)
            if aborted { return 0 }
            if score >= beta { return beta }
        }

        let offset = ply * Self.maxMovesPerPly
        let count = pos.generatePseudoMoves(into: &moveBuf, startOffset: offset, capturesOnly: false)
        let oppIdx = opp == .red ? 0 : 1
        let cm = prevMove != 0 ? counterMoves[oppIdx * 8100 + Int(prevMove >> 7) * 90 + Int(prevMove & 127)] : 0
        scoreMoves(pos, startOffset: offset, count: count, ply: ply, ttBestMove: ttBestMove, counterMove: cm)

        let k1 = killers[ply * 2]
        let k2 = killers[ply * 2 + 1]
        let originalAlpha = alpha
        var alpha = alpha
        var bestScore = -Self.inf
        var bestMove: Int32 = 0
        var legalCount = 0
        let futilityPrune = !inCheck && !isPV && depth <= 3 && abs(alpha) < Self.mateScore - 500 && (staticEval + 200 * depth <= alpha)

        for index in 0..<count {
            let move = pickNextMove(startOffset: offset, count: count, at: index)
            let fromSq = Int(move >> 7)
            let toSq = Int(move & 127)
            let movedCode = Int(pos.sq[fromSq])
            let capturedCode = Int(pos.sq[toSq])
            let isCapture = capturedCode != 0

            let undo = pos.makeMove(move)
            if pos.isKingAttacked(mover) {
                pos.unmakeMove(move, undo)
                continue
            }
            legalCount += 1

            let givesCheck = pos.isKingAttacked(opp)
            if futilityPrune && legalCount > 1 && !isCapture && !givesCheck && move != k1 && move != k2 && move != cm {
                pos.unmakeMove(move, undo)
                continue
            }

            repStack[repBase + ply + 1] = pos.zobrist
            repCheckStack[repBase + ply + 1] = givesCheck
            pushNNUEMove(from: ply, to: ply + 1, posAfterMove: pos, fromSq: fromSq, toSq: toSq, movedCode: movedCode, capturedCode: capturedCode)

            var score: Int
            if legalCount == 1 {
                score = -negamax(&pos, depth: depth - 1, alpha: -beta, beta: -alpha, ply: ply + 1, allowNull: true, prevMove: move)
            } else {
                var reduction = 0
                if depth >= 3 && legalCount >= 4 && !inCheck && !isCapture &&
                    move != k1 && move != k2 && move != cm && !givesCheck {
                    reduction = 1
                        + (depth >= 5 && legalCount >= 8 ? 1 : 0)
                        + (depth >= 8 && legalCount >= 16 ? 1 : 0)
                    reduction = min(reduction, depth - 1)
                }
                score = -negamax(&pos, depth: depth - 1 - reduction, alpha: -alpha - 1, beta: -alpha, ply: ply + 1, allowNull: true, prevMove: move)
                if !aborted && reduction > 0 && score > alpha {
                    score = -negamax(&pos, depth: depth - 1, alpha: -alpha - 1, beta: -alpha, ply: ply + 1, allowNull: true, prevMove: move)
                }
                if !aborted && score > alpha && score < beta {
                    score = -negamax(&pos, depth: depth - 1, alpha: -beta, beta: -alpha, ply: ply + 1, allowNull: true, prevMove: move)
                }
            }
            pos.unmakeMove(move, undo)
            if aborted { return 0 }

            if score > bestScore {
                bestScore = score
                bestMove = move
                if score > alpha {
                    alpha = score
                    if isPV { updatePV(ply: ply, move: move) }
                    if alpha >= beta {
                        if !isCapture {
                            if killers[ply * 2] != move {
                                killers[ply * 2 + 1] = killers[ply * 2]
                                killers[ply * 2] = move
                            }
                            if prevMove != 0 {
                                counterMoves[oppIdx * 8100 + Int(prevMove >> 7) * 90 + Int(prevMove & 127)] = move
                            }
                            let sideIdx = mover == .red ? 0 : 1
                            let hIdx = sideIdx * 8100 + Int(move >> 7) * 90 + Int(move & 127)
                            historyTable[hIdx] = min(60_000, historyTable[hIdx] + depth * depth)
                        }
                        break
                    }
                }
            }
        }

        if legalCount == 0 {
            // In Xiangqi, having no legal moves (checkmate or stalemate) is a loss.
            return -Self.mateScore + ply
        }

        let flag: TTFlag = bestScore <= originalAlpha ? .upper : (bestScore >= beta ? .lower : .exact)
        tt.store(
            key: pos.zobrist,
            move: bestMove,
            score: mateAdjusted(bestScore, offset: ply),
            staticEval: inCheck ? nil : staticEval,
            depth: depth,
            flag: flag
        )
        return bestScore
    }
}

public final class XiangqiSearchEngine: SearchEngine, @unchecked Sendable {
    private let tt: TranspositionTable
    private let evaluator: any Evaluator
    private let stopLock = NSLock()
    private var stopRequested = false

    public init(ttMegabytes: Int = 16, evaluator: (any Evaluator)? = nil) {
        self.tt = TranspositionTable(megabytes: ttMegabytes)
        self.evaluator = evaluator ?? DefaultEvaluator.make()
    }

    public func stop() {
        stopLock.lock()
        stopRequested = true
        stopLock.unlock()
    }

    public func newGame() {
        tt.newGeneration()
    }

    private func isStopped() -> Bool {
        stopLock.lock()
        let s = stopRequested
        stopLock.unlock()
        return s
    }

    public func search(_ pos: Position, historyHashes: [UInt64], limits: SearchLimits) -> SearchInfo? {
        stopLock.lock()
        stopRequested = false
        stopLock.unlock()

        var rootPos = pos
        let mover = rootPos.sideToMove
        var tempBuf = [Int32](repeating: 0, count: 128)
        let pseudoCount = rootPos.generatePseudoMoves(into: &tempBuf, startOffset: 0, capturesOnly: false)

        var rootMoves: [Int32] = []
        rootMoves.reserveCapacity(pseudoCount)
        for i in 0..<pseudoCount {
            let m = tempBuf[i]
            let u = rootPos.makeMove(m)
            if !rootPos.isKingAttacked(mover) {
                rootMoves.append(m)
            }
            rootPos.unmakeMove(m, u)
        }
        guard !rootMoves.isEmpty else { return nil }

        let startMs = SearchWorker.nowMs()
        let deadlineMs: UInt64 = limits.moveTimeMs.map { startMs + UInt64(max(1, $0)) } ?? .max
        let maxDepth = max(1, min(60, limits.depth))
        let multiPV = max(1, min(limits.multiPV, rootMoves.count))

        if rootMoves.count == 1 && multiPV == 1 && limits.noiseCp == 0 {
            let only = Position.unpackMove(rootMoves[0])
            let line = PVLine(move: only, score: .cp(0), depth: 1, pv: [only])
            return SearchInfo(depth: 1, nodes: 1, nps: 1, timeMs: 1, lines: [line])
        }

        // Launch Lazy SMP helper threads if requested
        final class StopFlag: @unchecked Sendable {
            private let lock = NSLock()
            private var value = false
            func get() -> Bool { lock.lock(); defer { lock.unlock() }; return value }
            func set() { lock.lock(); value = true; lock.unlock() }
        }
        let helpersFlag = StopFlag()
        let helperGroup = DispatchGroup()
        let helperWorkers: [SearchWorker] = (1..<limits.threads).map { _ in
            SearchWorker(tt: tt, evaluator: evaluator) { [weak self] in
                helpersFlag.get() || (self?.isStopped() ?? true)
            }
        }

        for (tid, hw) in helperWorkers.enumerated() {
            hw.prepare(historyHashes: historyHashes, rootHash: rootPos.zobrist)
            hw.deadlineMs = deadlineMs
            hw.nodeLimit = limits.nodes
            let helperDepth = maxDepth + (tid % 2)
            let initialPos = rootPos
            let hMoves = rootMoves
            helperGroup.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                var hPos = initialPos
                var ordered = hMoves
                hw.initNNUERoot(hPos)
                for d in 1...helperDepth {
                    if hw.aborted || SearchWorker.nowMs() >= deadlineMs { break }
                    var bestM = ordered[0]
                    var bestS = -SearchWorker.inf
                    for m in ordered {
                        if hw.aborted || SearchWorker.nowMs() >= deadlineMs { break }
                        let fromSq = Int(m >> 7)
                        let toSq = Int(m & 127)
                        let movedCode = Int(hPos.sq[fromSq])
                        let capturedCode = Int(hPos.sq[toSq])
                        let u = hPos.makeMove(m)
                        hw.repStack[hw.repBase + 1] = hPos.zobrist
                        hw.repCheckStack[hw.repBase + 1] = hPos.isKingAttacked(hPos.sideToMove)
                        hw.pushNNUEMove(from: 0, to: 1, posAfterMove: hPos, fromSq: fromSq, toSq: toSq, movedCode: movedCode, capturedCode: capturedCode)
                        let s = -hw.negamax(&hPos, depth: d - 1, alpha: -SearchWorker.inf, beta: SearchWorker.inf, ply: 1, allowNull: true, prevMove: m)
                        hPos.unmakeMove(m, u)
                        if hw.aborted { break }
                        if s > bestS {
                            bestS = s
                            bestM = m
                        }
                    }
                    if !hw.aborted, let idx = ordered.firstIndex(of: bestM), idx > 0 {
                        ordered.remove(at: idx)
                        ordered.insert(bestM, at: 0)
                    }
                }
                helperGroup.leave()
            }
        }

        defer {
            helpersFlag.set()
            helperGroup.wait()
        }

        let mainWorker = SearchWorker(tt: tt, evaluator: evaluator) { [weak self] in
            self?.isStopped() ?? true
        }
        mainWorker.prepare(historyHashes: historyHashes, rootHash: rootPos.zobrist)
        mainWorker.initNNUERoot(rootPos)
        mainWorker.deadlineMs = deadlineMs
        mainWorker.nodeLimit = limits.nodes

        var bestLines: [PVLine] = [PVLine(move: Position.unpackMove(rootMoves[0]), score: .cp(0), depth: 0, pv: [Position.unpackMove(rootMoves[0])])]
        var completedDepth = 0
        var prevBestScore = 0
        var stabilityCount = 0
        var lastBestMove = rootMoves[0]

        for depth in 1...maxDepth {
            if depth > 1 && (SearchWorker.nowMs() >= deadlineMs || isStopped()) { break }
            if let limit = limits.nodes, depth > 1, mainWorker.nodes >= limit { break }

            var alpha = -SearchWorker.inf
            var beta = SearchWorker.inf
            let useAsp = limits.allowAspiration && multiPV == 1 && depth >= 4
            if useAsp {
                alpha = prevBestScore - 45
                beta = prevBestScore + 45
            }

            var aspStep = 0
            var depthCandidates: [(move: Int32, score: Int, pv: [Move])] = []

            while true {
                mainWorker.aborted = false
                var a = alpha
                let b = beta
                var candidates: [(move: Int32, score: Int, pv: [Move])] = []
                candidates.reserveCapacity(rootMoves.count)

                for (i, m) in rootMoves.enumerated() {
                    if (depth > 1 && SearchWorker.nowMs() >= deadlineMs) || isStopped() {
                        mainWorker.aborted = true
                        break
                    }
                    let fromSq = Int(m >> 7)
                    let toSq = Int(m & 127)
                    let movedCode = Int(rootPos.sq[fromSq])
                    let capturedCode = Int(rootPos.sq[toSq])
                    let u = rootPos.makeMove(m)
                    mainWorker.repStack[mainWorker.repBase + 1] = rootPos.zobrist
                    mainWorker.repCheckStack[mainWorker.repBase + 1] = rootPos.isKingAttacked(rootPos.sideToMove)
                    mainWorker.pushNNUEMove(from: 0, to: 1, posAfterMove: rootPos, fromSq: fromSq, toSq: toSq, movedCode: movedCode, capturedCode: capturedCode)

                    var rawScore: Int
                    let isNoisyFinal = limits.noiseCp > 0 && depth == maxDepth
                    if i == 0 {
                        rawScore = -mainWorker.negamax(&rootPos, depth: depth - 1, alpha: -b, beta: -a, ply: 1, allowNull: true, prevMove: m)
                    } else if isNoisyFinal {
                        let bestSoFar = candidates.first?.score ?? -SearchWorker.inf
                        let margin = bestSoFar - limits.noiseCp
                        rawScore = -mainWorker.negamax(&rootPos, depth: depth - 1, alpha: -b, beta: -margin, ply: 1, allowNull: true, prevMove: m)
                    } else if multiPV > 1 {
                        if candidates.count < multiPV {
                            rawScore = -mainWorker.negamax(&rootPos, depth: depth - 1, alpha: -SearchWorker.inf, beta: SearchWorker.inf, ply: 1, allowNull: true, prevMove: m)
                        } else {
                            let nthScore = candidates[multiPV - 1].score
                            rawScore = -mainWorker.negamax(&rootPos, depth: depth - 1, alpha: -nthScore - 1, beta: -nthScore, ply: 1, allowNull: true, prevMove: m)
                            if !mainWorker.aborted && rawScore > nthScore {
                                rawScore = -mainWorker.negamax(&rootPos, depth: depth - 1, alpha: -SearchWorker.inf, beta: -nthScore, ply: 1, allowNull: true, prevMove: m)
                            }
                        }
                    } else {
                        rawScore = -mainWorker.negamax(&rootPos, depth: depth - 1, alpha: -a - 1, beta: -a, ply: 1, allowNull: true, prevMove: m)
                        if !mainWorker.aborted && rawScore > a && rawScore < b {
                            rawScore = -mainWorker.negamax(&rootPos, depth: depth - 1, alpha: -b, beta: -a, ply: 1, allowNull: true, prevMove: m)
                        }
                    }
                    rootPos.unmakeMove(m, u)
                    if mainWorker.aborted { break }

                    var score = rawScore
                    if isNoisyFinal {
                        score += Int.random(in: -(limits.noiseCp / 2)...(limits.noiseCp / 2))
                    }
                    let pv = mainWorker.extractValidatedPV(pos: rootPos, rootMove: m, maxCount: 8)
                    candidates.append((m, score, pv.isEmpty ? [Position.unpackMove(m)] : pv))
                    candidates.sort { $0.score > $1.score }
                    if candidates.count > multiPV {
                        a = max(a, candidates[0].score)
                    } else if i == 0 {
                        a = max(a, candidates[0].score)
                    }
                    if multiPV == 1 && a >= b { break }
                }

                if mainWorker.aborted { break }
                guard let top = candidates.first else { break }

                if useAsp && aspStep < 2 && (top.score <= alpha || top.score >= beta) {
                    aspStep += 1
                    let delta = aspStep == 1 ? 160 : SearchWorker.inf
                    alpha = top.score <= alpha ? max(-SearchWorker.inf, alpha - delta) : alpha
                    beta = top.score >= beta ? min(SearchWorker.inf, beta + delta) : beta
                    if delta == SearchWorker.inf {
                        alpha = -SearchWorker.inf
                        beta = SearchWorker.inf
                    }
                    continue
                }

                depthCandidates = candidates
                break
            }

            if mainWorker.aborted || depthCandidates.isEmpty { break }

            let top = depthCandidates[0]
            if top.move == lastBestMove { stabilityCount += 1 } else { stabilityCount = 1 }
            lastBestMove = top.move
            prevBestScore = top.score
            completedDepth = depth

            bestLines = depthCandidates.prefix(multiPV).map {
                PVLine(
                    move: Position.unpackMove($0.move),
                    score: SearchScore.fromRawScore($0.score),
                    depth: depth,
                    pv: $0.pv
                )
            }

            // Reorder top moves to front of rootMoves
            var reordered: [Int32] = []
            reordered.reserveCapacity(rootMoves.count)
            for c in depthCandidates.prefix(multiPV) {
                reordered.append(c.move)
            }
            for m in rootMoves where !reordered.contains(m) {
                reordered.append(m)
            }
            rootMoves = reordered

            if top.score >= SearchWorker.mateScore - 100 { break }

            if limits.allowEarlyExit, let timeBudget = limits.moveTimeMs {
                let elapsed = SearchWorker.nowMs() - startMs
                let secondScore = depthCandidates.count > 1 ? depthCandidates[1].score : -SearchWorker.inf
                if depth >= limits.earlyExitMinDepth && stabilityCount >= 4 &&
                    (top.score - secondScore) >= 80 &&
                    elapsed >= UInt64(timeBudget * 50 / 100) {
                    break
                }
            }
        }

        let totalNodes = mainWorker.nodes + helperWorkers.reduce(0) { $0 + $1.nodes }
        let elapsedMs = max(1, Int(SearchWorker.nowMs() - startMs))
        let nps = Int(totalNodes * 1000 / UInt64(elapsedMs))
        return SearchInfo(depth: completedDepth, nodes: totalNodes, nps: nps, timeMs: elapsedMs, lines: bestLines)
    }

    public func evaluateSingleMove(_ pos: Position, move: Move, historyHashes: [UInt64], depth: Int, timeMs: Int) -> PVLine? {
        stopLock.lock()
        stopRequested = false
        stopLock.unlock()

        let packed = Position.packMove(move)
        var rootPos = pos
        let startMs = SearchWorker.nowMs()
        let deadlineMs = startMs + UInt64(max(1, timeMs))
        let targetDepth = max(1, min(60, depth))

        let worker = SearchWorker(tt: tt, evaluator: evaluator) { [weak self] in
            self?.isStopped() ?? true
        }
        worker.prepare(historyHashes: historyHashes, rootHash: rootPos.zobrist)
        worker.initNNUERoot(rootPos)
        worker.deadlineMs = deadlineMs

        var lastScore = 0
        var lastPV: [Move] = [move]
        var doneDepth = 0

        for d in 1...targetDepth {
            if d > 1 && (SearchWorker.nowMs() >= deadlineMs || isStopped() || Task.isCancelled) { break }
            worker.aborted = false
            let fromSq = Int(packed >> 7)
            let toSq = Int(packed & 127)
            let movedCode = Int(rootPos.sq[fromSq])
            let capturedCode = Int(rootPos.sq[toSq])
            let u = rootPos.makeMove(packed)
            worker.repStack[worker.repBase + 1] = rootPos.zobrist
            worker.repCheckStack[worker.repBase + 1] = rootPos.isKingAttacked(rootPos.sideToMove)
            worker.pushNNUEMove(from: 0, to: 1, posAfterMove: rootPos, fromSq: fromSq, toSq: toSq, movedCode: movedCode, capturedCode: capturedCode)
            let score = -worker.negamax(&rootPos, depth: d - 1, alpha: -SearchWorker.inf, beta: SearchWorker.inf, ply: 1, allowNull: true, prevMove: packed)
            rootPos.unmakeMove(packed, u)
            if worker.aborted { break }
            lastScore = score
            let pv = worker.extractValidatedPV(pos: rootPos, rootMove: packed, maxCount: 8)
            lastPV = pv.isEmpty ? [move] : pv
            doneDepth = d
        }

        guard doneDepth > 0 else { return nil }
        return PVLine(move: move, score: SearchScore.fromRawScore(lastScore), depth: doneDepth, pv: lastPV)
    }
}
