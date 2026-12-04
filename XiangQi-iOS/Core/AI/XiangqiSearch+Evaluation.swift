import Foundation

extension XiangqiSearch {
    func evaluate(_ fb: FastBoard, sideToMove: Int, advancedEval: Bool) -> Int {
        var mg = fb.mg
        var eg = fb.eg
        var advisors = [0, 0]
        var elephants = [0, 0]
        var majorPieces = [0, 0]
        var attackers = [0, 0]
        var pawnColumns = [Int](repeating: 0, count: 18)
        let cells = fb.sq

        for square in cells.indices {
            let piece = cells[square]
            if piece == empty { continue }
            let side = piece <= 7 ? red : black
            let type = piece - side * 7
            let row = square / 9
            let column = square % 9
            let crossedRiver = side == red ? row <= 4 : row >= 5

            switch type {
            case pP:
                pawnColumns[side * 9 + column] += 1
                if crossedRiver {
                    mg[side] += 75
                    eg[side] += 110
                    if advancedEval && column > 0 && cells[square - 1] == piece {
                        mg[side] += 16
                        eg[side] += 24
                    }
                }
            case pA:
                advisors[side] += 1
            case pE:
                elephants[side] += 1
            case pR:
                majorPieces[side] += 2
                if advancedEval {
                    if row == (side == red ? 4 : 5) {
                        mg[side] += 12
                        eg[side] += 10
                    }
                    if (2...6).contains(column) && (side == red ? row <= 3 : row >= 6) {
                        attackers[side] += 1
                    }
                }
            case pC:
                majorPieces[side] += 1
                if column == 4 {
                    mg[side] += 18
                    eg[side] += 10
                }
                if advancedEval && (3...5).contains(column) && crossedRiver {
                    attackers[side] += 1
                }
            case pH where advancedEval:
                if row > 0 && cells[square - 9] != empty { mg[side] -= side == red ? 10 : 5 }
                if row < 9 && cells[square + 9] != empty { mg[side] -= side == black ? 10 : 5 }
                if column > 0 && cells[square - 1] != empty { mg[side] -= 5 }
                if column < 8 && cells[square + 1] != empty { mg[side] -= 5 }
                if (2...6).contains(column) && (side == red ? row <= 3 : row >= 6) {
                    attackers[side] += 1
                }
            default:
                break
            }
        }

        for square in cells.indices where cells[square] == pR || cells[square] == pR + 7 {
            let side = cells[square] <= 7 ? red : black
            let column = square % 9
            if pawnColumns[side * 9 + column] == 0 {
                let open = pawnColumns[(side ^ 1) * 9 + column] == 0
                let bonus = open ? (advancedEval ? 24 : 16) : 14
                mg[side] += bonus
                eg[side] += bonus
            }
        }

        for side in red...black {
            let opp = side ^ 1
            let advisorShield = advisors[side] == 2 ? 28 : (advisors[side] == 0 ? -36 - majorPieces[opp] * 6 : 0)
            let elephantShield = elephants[side] == 2 ? 22 : (elephants[side] == 0 ? -18 : 0)
            let shield = advisorShield + elephantShield
            mg[side] += shield - (advancedEval ? attackers[opp] * 16 : 0)
            eg[side] += shield >> 1
        }

        if advancedEval {
            mg[sideToMove] += 10
            eg[sideToMove] += 8
        }

        let opp = sideToMove ^ 1
        let phase = min(32, fb.phase)
        return ((mg[sideToMove] - mg[opp]) * phase + (eg[sideToMove] - eg[opp]) * (32 - phase)) >> 5
    }

    func scoreMoves(_ fb: FastBoard, moves: [Int], side: Int, ply: Int, ttBestMove: Int, cfg: TierConfig) -> [Int] {
        let sq = fb.sq
        let k1 = cfg.useKillers ? killers[ply * 2] : 0
        let k2 = cfg.useKillers ? killers[ply * 2 + 1] : 0
        let histBase = side * 8100

        return moves.map { m in
            if m == ttBestMove { return 1_000_000 }
            let to = m & 127
            let cap = sq[to]
            if cap != 0 {
                if !cfg.useMvvLva { return 100_000 }
                let capPt = cap <= 7 ? cap : cap - 7
                let atk = sq[m >> 7]
                let atkPt = atk <= 7 ? atk : atk - 7
                return 100_000 + mgVal[capPt] * 10 - mgVal[atkPt]
            }
            if cfg.useKillers {
                if m == k1 { return 80_000 }
                if m == k2 { return 70_000 }
            }
            if cfg.useHistory {
                let from = m >> 7
                return historyTable[histBase + from * 90 + to]
            }
            return 0
        }
    }

    func pickNextMove(_ moves: inout [Int], scores: inout [Int], at index: Int) -> Int {
        var best = index
        for candidate in (index + 1)..<moves.count where scores[candidate] > scores[best] {
            best = candidate
        }
        moves.swapAt(index, best)
        scores.swapAt(index, best)
        return moves[index]
    }

    func checkDeadline() -> Bool {
        searchNodes += 1
        if (searchNodes & 1023) == 0 && (nowMs() > searchDeadlineMs || Task.isCancelled) {
            searchAborted = true
        }
        return searchAborted
    }
}
