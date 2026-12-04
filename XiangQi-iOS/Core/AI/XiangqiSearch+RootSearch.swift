import Foundation

extension XiangqiSearch {
    func search(
        board: [[Piece?]],
        aiSide: Side,
        level: Int,
        historyNotations: [String] = [],
        recentPositions: [String] = [],
        forCoach: Bool = false
    ) -> XiangqiAI.Analysis? {
        let legal = XiangqiEngine.getLegalMoves(board, side: aiSide)
        guard !legal.isEmpty else { return nil }

        let tierNum = max(1, min(10, level == 0 ? 5 : level))
        let cfg = forCoach ? coachTier : (tiers[tierNum] ?? tiers[5]!)

        if cfg.useBook, let bookMove = pickOpeningBookMove(board, side: aiSide, historyNotations: historyNotations, useExpanded: cfg.expandedBook) {
            return XiangqiAI.Analysis(move: bookMove, score: 0, depth: 0)
        }

        var posCounts: [String: Int] = [:]
        for k in recentPositions { posCounts[k, default: 0] += 1 }

        let fb = FastBoard(board, ai: self)
        let side = aiSide == .red ? red : black
        let opp = side ^ 1

        let pseudo = generatePseudoMoves(fb, side: side, capturesOnly: false)
        var rootMoves: [Int] = []
        var rootPenalties: [Int] = []

        for m in pseudo {
            fb.makeMove(m, ai: self)
            if !isKingAttacked(fb, side: side) {
                rootMoves.append(m)
                var penalty = 0
                if !recentPositions.isEmpty {
                    let dm = decodeMove(m)
                    let nextB = XiangqiEngine.applyMove(board, move: dm)
                    let seen = posCounts[Self.boardKey(nextB, turn: aiSide.opposite)] ?? 0
                    if seen >= 2 { penalty = 900 }
                    else if seen == 1 { penalty = 280 }
                }
                rootPenalties.append(penalty)
            }
            fb.unmakeMove(ai: self)
        }

        guard !rootMoves.isEmpty else { return XiangqiAI.Analysis(move: legal[0], score: 0, depth: 0) }
        if rootMoves.count == 1 && !forCoach {
            return XiangqiAI.Analysis(move: decodeMove(rootMoves[0]), score: 0, depth: 0)
        }

        searchNodes = 0
        searchAborted = false
        searchDeadlineMs = nowMs() + UInt64(cfg.timeMs)

        var bestMove = rootMoves[0]
        var prevScore = 0.0
        var completedDepth = 0

        for depth in 1...cfg.depth {
            if depth > 1 && nowMs() > searchDeadlineMs { break }

            var alpha = -Double(inf)
            var beta = Double(inf)
            if cfg.useAspiration && depth >= 4 {
                alpha = prevScore - 45
                beta = prevScore + 45
            }

            var depthBestMove = bestMove
            var depthBestScore = -Double(inf)
            var aspStep = 0

            while true {
                var curBestMove = rootMoves[0]
                var curBestScore = -Double(inf)
                var a = alpha
                let b = beta
                searchAborted = false

                for i in 0..<rootMoves.count {
                    if Task.isCancelled || (depth > 1 && nowMs() > searchDeadlineMs) {
                        searchAborted = true
                        break
                    }
                    let m = rootMoves[i]
                    fb.makeMove(m, ai: self)
                    var rawScore: Double
                    let isNoisyFinal = cfg.noise > 0 && depth == cfg.depth
                    if i == 0 {
                        rawScore = -negamax(fb, side: opp, depth: depth - 1, alpha: -b, beta: -a, ply: 1, allowNull: true, cfg: cfg)
                    } else if isNoisyFinal {
                        let margin = curBestScore - Double(cfg.noise)
                        rawScore = -negamax(fb, side: opp, depth: depth - 1, alpha: -b, beta: -margin, ply: 1, allowNull: true, cfg: cfg)
                    } else {
                        rawScore = -negamax(fb, side: opp, depth: depth - 1, alpha: -a - 1, beta: -a, ply: 1, allowNull: true, cfg: cfg)
                        if !searchAborted && rawScore > a && rawScore < b {
                            rawScore = -negamax(fb, side: opp, depth: depth - 1, alpha: -b, beta: -a, ply: 1, allowNull: true, cfg: cfg)
                        }
                    }
                    fb.unmakeMove(ai: self)
                    if searchAborted { break }

                    var score = rawScore - Double(rootPenalties[i])
                    if isNoisyFinal {
                        score += (Double.random(in: 0..<1) - 0.5) * Double(cfg.noise)
                    }
                    if score > curBestScore {
                        curBestScore = score
                        curBestMove = m
                    }
                    if score > a { a = score }
                }

                if searchAborted { break }

                if cfg.useAspiration && depth >= 4 && aspStep < 2 && (curBestScore <= alpha || curBestScore >= beta) {
                    aspStep += 1
                    let delta = aspStep == 1 ? 160 : Double(inf)
                    alpha = curBestScore <= alpha ? max(-Double(inf), alpha - delta) : alpha
                    beta = curBestScore >= beta ? min(Double(inf), beta + delta) : beta
                    if delta == Double(inf) {
                        alpha = -Double(inf)
                        beta = Double(inf)
                    }
                    continue
                }

                depthBestScore = curBestScore
                depthBestMove = curBestMove
                break
            }

            if !searchAborted {
                bestMove = depthBestMove
                prevScore = depthBestScore
                completedDepth = depth
                if let idx = rootMoves.firstIndex(of: bestMove), idx > 0 {
                    rootMoves.remove(at: idx)
                    rootMoves.insert(bestMove, at: 0)
                    let p = rootPenalties.remove(at: idx)
                    rootPenalties.insert(p, at: 0)
                }
                if depthBestScore >= Double(mateScore - 100) { break }
            } else {
                break
            }
        }

        return XiangqiAI.Analysis(move: decodeMove(bestMove), score: prevScore, depth: completedDepth)
    }

    func evaluateMoveQuality(
        boardBefore: [[Piece?]],
        actualMove: Move,
        playerSide: Side,
        historyNotations: [String] = []
    ) -> (drop: Int, bestMove: Move?) {
        let moves = XiangqiEngine.getLegalMoves(boardBefore, side: playerSide)
        guard moves.contains(actualMove) else { return (0, nil) }

        if historyNotations.count <= 3 {
            let key = historyNotations.map(legacyBookNotation).joined(separator: " ")
            let actualNote = legacyBookNotation(XiangqiEngine.toNotation(boardBefore: boardBefore, move: actualMove))
            if let book = openingBook[key], book.contains(actualNote) {
                return (0, actualMove)
            }
        }

        let cfg = tiers[9]!
        let fb = FastBoard(boardBefore, ai: self)
        let opp = playerSide == .red ? black : red

        searchNodes = 0
        searchAborted = false
        searchDeadlineMs = nowMs() + 400

        // Keep automatic reviews bounded and only compare fully searched rounds.
        var result: (drop: Int, bestMove: Move?) = (0, actualMove)
        for depth in 1...3 {
            var bestScore = -Double(inf)
            var bestMove = actualMove
            var actualScore = 0.0
            for move in moves {
                if Task.isCancelled || nowMs() >= searchDeadlineMs { return result }
                let packed = ((move.fromR * 9 + move.fromC) << 7) | (move.toR * 9 + move.toC)
                fb.makeMove(packed, ai: self)
                let score = -negamax(fb, side: opp, depth: depth, alpha: -Double(inf), beta: Double(inf), ply: 1, allowNull: true, cfg: cfg)
                fb.unmakeMove(ai: self)
                if searchAborted { return result }
                if move == actualMove { actualScore = score }
                if score > bestScore {
                    bestScore = score
                    bestMove = move
                }
            }
            result = (Int(max(0, bestScore - actualScore)), bestMove)
        }
        return result
    }
}
