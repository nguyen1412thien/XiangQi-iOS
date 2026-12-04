import Foundation

extension XiangqiSearch {
    func quiescence(
        _ fb: FastBoard, side: Int, alpha: Double, beta: Double,
        qPly: Int, ply: Int, cfg: TierConfig
    ) -> Double {
        if checkDeadline() { return 0 }

        let standPat = Double(evaluate(fb, sideToMove: side, advancedEval: cfg.advancedEval))
        if qPly >= 4 || ply >= maxPly { return standPat }
        if standPat >= beta { return beta }
        var alpha = max(alpha, standPat)

        let includeChecks = cfg.checkQSearch && qPly < 2
        var moves = generatePseudoMoves(fb, side: side, capturesOnly: !includeChecks)
        var scores = scoreMoves(fb, moves: moves, side: side, ply: ply, ttBestMove: 0, cfg: cfg)
        let opp = side ^ 1

        for index in moves.indices {
            let move = pickNextMove(&moves, scores: &scores, at: index)
            let isCapture = fb.sq[move & 127] != empty
            fb.makeMove(move, ai: self)
            if isKingAttacked(fb, side: side) || (!isCapture && !isKingAttacked(fb, side: opp)) {
                fb.unmakeMove(ai: self)
                continue
            }
            let score = -quiescence(fb, side: opp, alpha: -beta, beta: -alpha, qPly: qPly + 1, ply: ply + 1, cfg: cfg)
            fb.unmakeMove(ai: self)
            if searchAborted { return 0 }
            if score >= beta { return beta }
            alpha = max(alpha, score)
        }
        return alpha
    }

    func mateAdjustedScore(_ score: Int, offset: Int) -> Int {
        if score >= mateScore - 500 { return score + offset }
        if score <= -mateScore + 500 { return score - offset }
        return score
    }

    func hasNonPawnMaterial(_ fb: FastBoard, side: Int) -> Bool {
        let offset = side * 7
        return fb.sq.contains { piece in
            piece == pR + offset || piece == pC + offset || piece == pH + offset
        }
    }

    func negamax(
        _ fb: FastBoard, side: Int, depth: Int, alpha: Double, beta: Double,
        ply: Int, allowNull: Bool, cfg: TierConfig
    ) -> Double {
        if checkDeadline() { return 0 }
        if ply >= maxPly {
            return Double(evaluate(fb, sideToMove: side, advancedEval: cfg.advancedEval))
        }

        let inCheck = isKingAttacked(fb, side: side)
        var depth = depth
        if cfg.useCheckExt && inCheck && depth < 10 && ply < 24 { depth += 1 }
        if depth <= 0 {
            if cfg.useQSearch {
                return quiescence(fb, side: side, alpha: alpha, beta: beta, qPly: 0, ply: ply, cfg: cfg)
            }
            return Double(evaluate(fb, sideToMove: side, advancedEval: cfg.advancedEval))
        }

        let isPV = beta - alpha > 1
        let ttIndex = Int(fb.hashHi ^ fb.hashLo) & ttMask
        var ttBestMove = 0
        if cfg.useTT && ttDepth[ttIndex] > 0 && ttKeyHi[ttIndex] == fb.hashHi && ttKeyLo[ttIndex] == fb.hashLo {
            ttBestMove = ttMove[ttIndex]
            if !isPV && ttDepth[ttIndex] - 1 >= depth {
                let score = Double(mateAdjustedScore(ttScore[ttIndex], offset: -ply))
                let flag = ttFlag[ttIndex]
                if flag == ttExact || (flag == ttLower && score >= beta) || (flag == ttUpper && score <= alpha) {
                    return score
                }
            }
        }

        let opp = side ^ 1
        if cfg.useNMP && allowNull && !inCheck && !isPV && depth >= 3 && hasNonPawnMaterial(fb, side: side) {
            let reduction = depth >= 6 ? 3 : 2
            fb.toggleSide(ai: self)
            let score = -negamax(fb, side: opp, depth: depth - 1 - reduction, alpha: -beta, beta: -beta + 1, ply: ply + 1, allowNull: false, cfg: cfg)
            fb.toggleSide(ai: self)
            if searchAborted { return 0 }
            if score >= beta { return beta }
        }

        var moves = generatePseudoMoves(fb, side: side, capturesOnly: false)
        var scores = scoreMoves(fb, moves: moves, side: side, ply: ply, ttBestMove: ttBestMove, cfg: cfg)
        let killer1 = cfg.useKillers ? killers[ply * 2] : 0
        let killer2 = cfg.useKillers ? killers[ply * 2 + 1] : 0
        let originalAlpha = alpha
        var alpha = alpha
        var bestScore = -Double(inf)
        var bestMove = 0
        var legalCount = 0

        for index in moves.indices {
            let move = pickNextMove(&moves, scores: &scores, at: index)
            let isCapture = fb.sq[move & 127] != empty
            fb.makeMove(move, ai: self)
            if isKingAttacked(fb, side: side) {
                fb.unmakeMove(ai: self)
                continue
            }
            legalCount += 1

            var score: Double
            if legalCount == 1 {
                score = -negamax(fb, side: opp, depth: depth - 1, alpha: -beta, beta: -alpha, ply: ply + 1, allowNull: true, cfg: cfg)
            } else {
                var reduction = 0
                if cfg.useLMR && depth >= 3 && legalCount >= 4 && !inCheck && !isCapture &&
                    move != killer1 && move != killer2 && !isKingAttacked(fb, side: opp) {
                    reduction = depth >= 6 && legalCount >= 10 ? 2 : 1
                }
                score = -negamax(fb, side: opp, depth: depth - 1 - reduction, alpha: -alpha - 1, beta: -alpha, ply: ply + 1, allowNull: true, cfg: cfg)
                if !searchAborted && reduction > 0 && score > alpha {
                    score = -negamax(fb, side: opp, depth: depth - 1, alpha: -alpha - 1, beta: -alpha, ply: ply + 1, allowNull: true, cfg: cfg)
                }
                if !searchAborted && score > alpha && score < beta {
                    score = -negamax(fb, side: opp, depth: depth - 1, alpha: -beta, beta: -alpha, ply: ply + 1, allowNull: true, cfg: cfg)
                }
            }
            fb.unmakeMove(ai: self)
            if searchAborted { return 0 }

            if score > bestScore {
                bestScore = score
                bestMove = move
                if score > alpha {
                    alpha = score
                    if alpha >= beta {
                        if !isCapture {
                            if cfg.useKillers && killers[ply * 2] != move {
                                killers[ply * 2 + 1] = killers[ply * 2]
                                killers[ply * 2] = move
                            }
                            if cfg.useHistory {
                                let historyIndex = side * 8100 + (move >> 7) * 90 + (move & 127)
                                historyTable[historyIndex] = min(60_000, historyTable[historyIndex] + depth * depth)
                            }
                        }
                        break
                    }
                }
            }
        }

        if legalCount == 0 { return Double(-mateScore + ply) }
        if cfg.useTT && bestMove != 0 {
            ttKeyHi[ttIndex] = fb.hashHi
            ttKeyLo[ttIndex] = fb.hashLo
            ttDepth[ttIndex] = depth + 1
            ttScore[ttIndex] = mateAdjustedScore(Int(bestScore), offset: ply)
            ttMove[ttIndex] = bestMove
            ttFlag[ttIndex] = bestScore <= originalAlpha ? ttUpper : (bestScore >= beta ? ttLower : ttExact)
        }
        return bestScore
    }
}
