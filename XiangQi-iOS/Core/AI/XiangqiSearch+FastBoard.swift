import Foundation

extension XiangqiSearch {
    final class FastBoard {
        var sq = [Int](repeating: 0, count: 90)
        var kingSq = [-1, -1]
        var mg = [0, 0]
        var eg = [0, 0]
        var phase = 0
        var hashHi: UInt32 = 0
        var hashLo: UInt32 = 0

        var undoMove = [Int](repeating: 0, count: 256)
        var undoCap = [Int](repeating: 0, count: 256)
        var undoSp = 0

        init(_ board: [[Piece?]], ai: XiangqiSearch) {
            for r in 0..<10 {
                for c in 0..<9 {
                    let s = r * 9 + c
                    let p = ai.pieceID(board[r][c])
                    sq[s] = p
                    if p != 0 {
                        let side = p <= 7 ? 0 : 1
                        let pt = p <= 7 ? p : p - 7
                        if pt == ai.pK { kingSq[side] = s }
                        mg[side] += ai.mgVal[pt] + ai.pst[p * 90 + s]
                        eg[side] += ai.egVal[pt] + ai.pst[p * 90 + s]
                        phase += ai.phaseWeight[pt]
                        hashHi ^= ai.zobristHi[p * 90 + s]
                        hashLo ^= ai.zobristLo[p * 90 + s]
                    }
                }
            }
        }

        func makeMove(_ m: Int, ai: XiangqiSearch) {
            let from = m >> 7
            let to = m & 127
            let p = sq[from]
            let cap = sq[to]

            undoMove[undoSp] = m
            undoCap[undoSp] = cap
            undoSp += 1

            let side = p <= 7 ? 0 : 1
            let pt = p <= 7 ? p : p - 7

            hashHi ^= ai.zobristSideHi ^ ai.zobristHi[p * 90 + from] ^ ai.zobristHi[p * 90 + to]
            hashLo ^= ai.zobristSideLo ^ ai.zobristLo[p * 90 + from] ^ ai.zobristLo[p * 90 + to]

            let pstDiff = ai.pst[p * 90 + to] - ai.pst[p * 90 + from]
            mg[side] += pstDiff
            eg[side] += pstDiff
            if pt == ai.pK { kingSq[side] = to }

            if cap != 0 {
                let capSide = side ^ 1
                let capPt = cap <= 7 ? cap : cap - 7
                hashHi ^= ai.zobristHi[cap * 90 + to]
                hashLo ^= ai.zobristLo[cap * 90 + to]
                mg[capSide] -= ai.mgVal[capPt] + ai.pst[cap * 90 + to]
                eg[capSide] -= ai.egVal[capPt] + ai.pst[cap * 90 + to]
                phase -= ai.phaseWeight[capPt]
            }

            sq[to] = p
            sq[from] = 0
        }

        func unmakeMove(ai: XiangqiSearch) {
            undoSp -= 1
            let m = undoMove[undoSp]
            let cap = undoCap[undoSp]
            let from = m >> 7
            let to = m & 127
            let p = sq[to]
            let side = p <= 7 ? 0 : 1
            let pt = p <= 7 ? p : p - 7

            hashHi ^= ai.zobristSideHi ^ ai.zobristHi[p * 90 + from] ^ ai.zobristHi[p * 90 + to]
            hashLo ^= ai.zobristSideLo ^ ai.zobristLo[p * 90 + from] ^ ai.zobristLo[p * 90 + to]

            let pstDiff = ai.pst[p * 90 + to] - ai.pst[p * 90 + from]
            mg[side] -= pstDiff
            eg[side] -= pstDiff
            if pt == ai.pK { kingSq[side] = from }

            if cap != 0 {
                let capSide = side ^ 1
                let capPt = cap <= 7 ? cap : cap - 7
                hashHi ^= ai.zobristHi[cap * 90 + to]
                hashLo ^= ai.zobristLo[cap * 90 + to]
                mg[capSide] += ai.mgVal[capPt] + ai.pst[cap * 90 + to]
                eg[capSide] += ai.egVal[capPt] + ai.pst[cap * 90 + to]
                phase += ai.phaseWeight[capPt]
            }

            sq[from] = p
            sq[to] = cap
        }

        func toggleSide(ai: XiangqiSearch) {
            hashHi ^= ai.zobristSideHi
            hashLo ^= ai.zobristSideLo
        }
    }
}
