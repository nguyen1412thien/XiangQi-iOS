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

// Each request owns its search state, like Mobile's per-request worker.
private final class XiangqiSearch {

    private let empty = 0
    private let pK = 1, pA = 2, pE = 3, pH = 4, pR = 5, pC = 6, pP = 7
    private let red = 0, black = 1

    private let mgVal = [0, 10000, 200, 200, 400, 900, 460, 100]
    private let egVal = [0, 10000, 210, 200, 440, 950, 410, 130]
    private let phaseWeight = [0, 0, 0, 0, 2, 4, 2, 0]

    private let mateScore = 90000
    private let inf = 200000
    private let maxPly = 64

    // Piece-Square Tables (for Red, flipped vertically for Black)
    private let pawnPST: [Int] = [
         9,  9,  9, 11, 13, 11,  9,  9,  9,
        19, 24, 34, 42, 44, 42, 34, 24, 19,
        19, 24, 32, 37, 37, 37, 32, 24, 19,
        19, 23, 27, 29, 30, 29, 27, 23, 19,
        14, 18, 20, 27, 29, 27, 20, 18, 14,
         7,  0, 13,  0, 16,  0, 13,  0,  7,
         7,  0,  7,  0, 15,  0,  7,  0,  7,
         0,  0,  0,  0,  0,  0,  0,  0,  0,
         0,  0,  0,  0,  0,  0,  0,  0,  0,
         0,  0,  0,  0,  0,  0,  0,  0,  0
    ]

    private let horsePST: [Int] = [
         4,  8, 16, 12,  4, 12, 16,  8,  4,
         4, 10, 28, 16,  8, 16, 28, 10,  4,
        12, 14, 16, 20, 18, 20, 16, 14, 12,
         8, 24, 18, 24, 20, 24, 18, 24,  8,
         6, 16, 14, 18, 16, 18, 14, 16,  6,
         4, 12, 16, 14, 12, 14, 16, 12,  4,
         2,  6,  8,  6, 10,  6,  8,  6,  2,
         4,  2,  8,  8,  4,  8,  8,  2,  4,
         0,  2,  4,  4, -2,  4,  4,  2,  0,
         0, -4,  0,  0,  0,  0,  0, -4,  0
    ]

    private let rookPST: [Int] = [
        14, 14, 12, 18, 16, 18, 12, 14, 14,
        16, 20, 18, 24, 26, 24, 18, 20, 16,
        12, 12, 12, 18, 18, 18, 12, 12, 12,
        12, 18, 16, 22, 22, 22, 16, 18, 12,
        12, 14, 12, 18, 18, 18, 12, 14, 12,
        12, 16, 14, 20, 20, 20, 14, 16, 12,
         6, 10,  8, 14, 14, 14,  8, 10,  6,
         4,  8,  6, 14, 12, 14,  6,  8,  4,
         8,  4,  8, 16,  8, 16,  8,  4,  8,
        -2, 10,  6, 14, 12, 14,  6, 10, -2
    ]

    private let cannonPST: [Int] = [
         6,  4,  0, -10, -12, -10,  0,  4,  6,
         2,  2,  0,  -4, -14,  -4,  0,  2,  2,
         2,  2,  0, -10,  -8, -10,  0,  2,  2,
         0,  0, -2,   4,  10,   4, -2,  0,  0,
         0,  0,  0,   2,   8,   2,  0,  0,  0,
        -2,  0,  4,   2,   6,   2,  4,  0, -2,
         0,  0,  0,   2,   4,   2,  0,  0,  0,
         4,  0,  8,   6,  10,   6,  8,  0,  4,
         0,  2,  4,   6,   6,   6,  4,  2,  0,
         0,  0,  2,   6,   6,   6,  2,  0,  0
    ]

    private var pst = [Int](repeating: 0, count: 15 * 90)
    private var zobristHi = [UInt32](repeating: 0, count: 15 * 90)
    private var zobristSideHi: UInt32 = 0
    private var zobristSideLo: UInt32 = 0
    private var zobristLo = [UInt32](repeating: 0, count: 15 * 90)

    private let ttSize = 1 << 16
    private var ttMask: Int { ttSize - 1 }
    private let ttExact: UInt8 = 0
    private let ttLower: UInt8 = 1
    private let ttUpper: UInt8 = 2
    private var ttKeyHi = [UInt32](repeating: 0, count: 1 << 16)
    private var ttKeyLo = [UInt32](repeating: 0, count: 1 << 16)
    private var ttDepth = [Int](repeating: 0, count: 1 << 16)
    private var ttFlag = [UInt8](repeating: 0, count: 1 << 16)
    private var ttScore = [Int](repeating: 0, count: 1 << 16)
    private var ttMove = [Int](repeating: 0, count: 1 << 16)

    private var killers = [Int](repeating: 0, count: 64 * 2)
    private var historyTable = [Int](repeating: 0, count: 2 * 8100)

    struct TierConfig {
        let depth: Int
        let timeMs: Int
        let noise: Int
        let useBook: Bool
        let expandedBook: Bool
        let useMvvLva: Bool
        let useQSearch: Bool
        let useKillers: Bool
        let useHistory: Bool
        let advancedEval: Bool
        let useTT: Bool
        let useNMP: Bool
        let useCheckExt: Bool
        let useLMR: Bool
        let useAspiration: Bool
        let checkQSearch: Bool
    }

    private let tiers: [Int: TierConfig] = [
        1:  TierConfig(depth: 1,  timeMs: 150,  noise: 180, useBook: false, expandedBook: false, useMvvLva: false, useQSearch: false, useKillers: false, useHistory: false, advancedEval: false, useTT: false, useNMP: false, useCheckExt: false, useLMR: false, useAspiration: false, checkQSearch: false),
        2:  TierConfig(depth: 2,  timeMs: 250,  noise: 120, useBook: false, expandedBook: false, useMvvLva: true,  useQSearch: false, useKillers: false, useHistory: false, advancedEval: false, useTT: false, useNMP: false, useCheckExt: false, useLMR: false, useAspiration: false, checkQSearch: false),
        3:  TierConfig(depth: 2,  timeMs: 350,  noise: 75,  useBook: false, expandedBook: false, useMvvLva: true,  useQSearch: true,  useKillers: false, useHistory: false, advancedEval: false, useTT: false, useNMP: false, useCheckExt: false, useLMR: false, useAspiration: false, checkQSearch: false),
        4:  TierConfig(depth: 3,  timeMs: 500,  noise: 40,  useBook: true,  expandedBook: false, useMvvLva: true,  useQSearch: true,  useKillers: true,  useHistory: false, advancedEval: false, useTT: false, useNMP: false, useCheckExt: false, useLMR: false, useAspiration: false, checkQSearch: false),
        5:  TierConfig(depth: 4,  timeMs: 800,  noise: 18,  useBook: true,  expandedBook: false, useMvvLva: true,  useQSearch: true,  useKillers: true,  useHistory: true,  advancedEval: true,  useTT: false, useNMP: false, useCheckExt: false, useLMR: false, useAspiration: false, checkQSearch: false),
        6:  TierConfig(depth: 5,  timeMs: 1200, noise: 8,   useBook: true,  expandedBook: false, useMvvLva: true,  useQSearch: true,  useKillers: true,  useHistory: true,  advancedEval: true,  useTT: true,  useNMP: false, useCheckExt: false, useLMR: false, useAspiration: false, checkQSearch: false),
        7:  TierConfig(depth: 6,  timeMs: 1800, noise: 3,   useBook: true,  expandedBook: false, useMvvLva: true,  useQSearch: true,  useKillers: true,  useHistory: true,  advancedEval: true,  useTT: true,  useNMP: true,  useCheckExt: true,  useLMR: false, useAspiration: false, checkQSearch: false),
        8:  TierConfig(depth: 7,  timeMs: 2600, noise: 0,   useBook: true,  expandedBook: false, useMvvLva: true,  useQSearch: true,  useKillers: true,  useHistory: true,  advancedEval: true,  useTT: true,  useNMP: true,  useCheckExt: true,  useLMR: true,  useAspiration: true,  checkQSearch: false),
        9:  TierConfig(depth: 8,  timeMs: 3800, noise: 0,   useBook: true,  expandedBook: false, useMvvLva: true,  useQSearch: true,  useKillers: true,  useHistory: true,  advancedEval: true,  useTT: true,  useNMP: true,  useCheckExt: true,  useLMR: true,  useAspiration: true,  checkQSearch: true),
        10: TierConfig(depth: 12, timeMs: 5500, noise: 0,   useBook: true,  expandedBook: true,  useMvvLva: true,  useQSearch: true,  useKillers: true,  useHistory: true,  advancedEval: true,  useTT: true,  useNMP: true,  useCheckExt: true,  useLMR: true,  useAspiration: true,  checkQSearch: true)
    ]

    private let openingBook: [String: [String]] = [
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

    private let expandedBook: [String: [String]] = [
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

    private var searchNodes = 0
    private var searchAborted = false
    private var searchDeadlineMs: UInt64 = 0

    init() {
        for sq in 0..<90 {
            let r = sq / 9
            let c = sq % 9
            let br = 9 - r
            let bsq = br * 9 + c

            pst[pP * 90 + sq] = pawnPST[sq]
            pst[pH * 90 + sq] = horsePST[sq]
            pst[pR * 90 + sq] = rookPST[sq]
            pst[pC * 90 + sq] = cannonPST[sq]

            pst[(7 + pP) * 90 + sq] = pawnPST[bsq]
            pst[(7 + pH) * 90 + sq] = horsePST[bsq]
            pst[(7 + pR) * 90 + sq] = rookPST[bsq]
            pst[(7 + pC) * 90 + sq] = cannonPST[bsq]
        }

        var seed: UInt32 = 0x9e3779b9
        func nextHash() -> UInt32 {
            seed &+= 0x6d2b79f5
            var hash = (seed ^ (seed >> 15)) &* (1 | seed)
            hash = (hash &+ ((hash ^ (hash >> 7)) &* (61 | hash))) ^ hash
            return hash ^ (hash >> 14)
        }
        for i in 90..<(15 * 90) {
            zobristHi[i] = nextHash()
            zobristLo[i] = nextHash()
        }
        zobristSideHi = nextHash()
        zobristSideLo = nextHash()
    }

    private func pieceID(_ piece: Piece?) -> Int {
        guard let piece else { return empty }
        let base: Int = switch piece.type {
        case .king: pK
        case .advisor: pA
        case .elephant: pE
        case .horse: pH
        case .rook: pR
        case .cannon: pC
        case .pawn: pP
        }
        return piece.side == .red ? base : (base + 7)
    }

    private func nowMs() -> UInt64 {
        DispatchTime.now().uptimeNanoseconds / 1_000_000
    }

    private final class FastBoard {
        var sq = [Int](repeating: 0, count: 90)
        var kingSq = [-1, -1]
        var mg = [0, 0]
        var eg = [0, 0]
        var phase = 0
        var hashHi: UInt32 = 0
        var hashLo: UInt32 = 0

        private var undoMove = [Int](repeating: 0, count: 256)
        private var undoCap = [Int](repeating: 0, count: 256)
        private var undoSp = 0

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

    private func isKingAttacked(_ fb: FastBoard, side: Int) -> Bool {
        let kSq = fb.kingSq[side]
        guard kSq >= 0 else { return true }
        let oppK = fb.kingSq[side ^ 1]
        let kr = kSq / 9
        let kc = kSq % 9
        let oppOffset = side == red ? 7 : 0
        let sq = fb.sq

        // 1. Flying general
        if oppK >= 0 && oppK % 9 == kc {
            let minR = min(kr, oppK / 9) + 1
            let maxR = max(kr, oppK / 9)
            var blocked = false
            for r in minR..<max(minR, maxR) {
                if sq[r * 9 + kc] != 0 { blocked = true; break }
            }
            if !blocked { return true }
        }

        let oppR = oppOffset + pR
        let oppC = oppOffset + pC
        let oppH = oppOffset + pH
        let oppP = oppOffset + pP

        // 2. Rook & Cannon orthogonal
        let dirs = [-9, 9, -1, 1]
        for i in 0..<4 {
            let d = dirs[i]
            let isHoriz = i >= 2
            var s = kSq + d
            var jumped = false
            while s >= 0 && s < 90 {
                if isHoriz && (s / 9 != kr) { break }
                let p = sq[s]
                if p != 0 {
                    if !jumped {
                        if p == oppR { return true }
                        jumped = true
                    } else {
                        if p == oppC { return true }
                        break
                    }
                }
                s += d
            }
        }

        // 3. Horse
        let hChecks = [
            (-2, -1, -1, -1), (-2, 1, -1, 1),
            (2, -1, 1, -1), (2, 1, 1, 1),
            (-1, -2, -1, -1), (1, -2, 1, -1),
            (-1, 2, -1, 1), (1, 2, 1, 1)
        ]
        for (dr, dc, lr, lc) in hChecks {
            let hr = kr + dr, hc = kc + dc
            if hr >= 0 && hr < 10 && hc >= 0 && hc < 9 {
                if sq[hr * 9 + hc] == oppH && sq[(kr + lr) * 9 + (kc + lc)] == 0 {
                    return true
                }
            }
        }

        // 4. Pawn
        let pawnForwardRow = side == red ? kr - 1 : kr + 1
        if pawnForwardRow >= 0 && pawnForwardRow < 10 {
            if sq[pawnForwardRow * 9 + kc] == oppP { return true }
        }
        if kc > 0 && sq[kSq - 1] == oppP { return true }
        if kc < 8 && sq[kSq + 1] == oppP { return true }

        return false
    }

    private func generatePseudoMoves(_ fb: FastBoard, side: Int, capturesOnly: Bool) -> [Int] {
        var out: [Int] = []
        out.reserveCapacity(64)
        let sq = fb.sq
        let minP = side == red ? 1 : 8
        let maxP = side == red ? 7 : 14
        let oppMin = side == red ? 8 : 1
        let oppMax = side == red ? 14 : 7

        @inline(__always)
        func addMove(_ from: Int, _ to: Int) {
            let target = sq[to]
            if target >= minP && target <= maxP { return }
            if capturesOnly && target == 0 { return }
            out.append((from << 7) | to)
        }

        for s in 0..<90 {
            let p = sq[s]
            if p < minP || p > maxP { continue }
            let pt = side == red ? p : p - 7
            let r = s / 9
            let c = s % 9

            switch pt {
            case pK:
                let rMin = side == red ? 7 : 0
                let rMax = side == red ? 9 : 2
                if r > rMin { addMove(s, s - 9) }
                if r < rMax { addMove(s, s + 9) }
                if c > 3 { addMove(s, s - 1) }
                if c < 5 { addMove(s, s + 1) }
            case pA:
                let rMin = side == red ? 7 : 0
                let rMax = side == red ? 9 : 2
                if r > rMin && c > 3 { addMove(s, s - 10) }
                if r > rMin && c < 5 { addMove(s, s - 8) }
                if r < rMax && c > 3 { addMove(s, s + 8) }
                if r < rMax && c < 5 { addMove(s, s + 10) }
            case pE:
                let rMin = side == red ? 5 : 0
                let rMax = side == red ? 9 : 4
                if r - 2 >= rMin && c - 2 >= 0 && sq[s - 10] == 0 { addMove(s, s - 20) }
                if r - 2 >= rMin && c + 2 <= 8 && sq[s - 8] == 0 { addMove(s, s - 16) }
                if r + 2 <= rMax && c - 2 >= 0 && sq[s + 8] == 0 { addMove(s, s + 16) }
                if r + 2 <= rMax && c + 2 <= 8 && sq[s + 10] == 0 { addMove(s, s + 20) }
            case pH:
                if r >= 2 && sq[s - 9] == 0 {
                    if c >= 1 { addMove(s, s - 19) }
                    if c <= 7 { addMove(s, s - 17) }
                }
                if r <= 7 && sq[s + 9] == 0 {
                    if c >= 1 { addMove(s, s + 17) }
                    if c <= 7 { addMove(s, s + 19) }
                }
                if c >= 2 && sq[s - 1] == 0 {
                    if r >= 1 { addMove(s, s - 11) }
                    if r <= 8 { addMove(s, s + 7) }
                }
                if c <= 6 && sq[s + 1] == 0 {
                    if r >= 1 { addMove(s, s - 7) }
                    if r <= 8 { addMove(s, s + 11) }
                }
            case pR:
                var nr = r - 1
                while nr >= 0 {
                    let ts = nr * 9 + c; let t = sq[ts]
                    if t == 0 { if !capturesOnly { out.append((s << 7) | ts) } }
                    else { if t >= oppMin && t <= oppMax { out.append((s << 7) | ts) }; break }
                    nr -= 1
                }
                nr = r + 1
                while nr < 10 {
                    let ts = nr * 9 + c; let t = sq[ts]
                    if t == 0 { if !capturesOnly { out.append((s << 7) | ts) } }
                    else { if t >= oppMin && t <= oppMax { out.append((s << 7) | ts) }; break }
                    nr += 1
                }
                var nc = c - 1
                while nc >= 0 {
                    let ts = r * 9 + nc; let t = sq[ts]
                    if t == 0 { if !capturesOnly { out.append((s << 7) | ts) } }
                    else { if t >= oppMin && t <= oppMax { out.append((s << 7) | ts) }; break }
                    nc -= 1
                }
                nc = c + 1
                while nc < 9 {
                    let ts = r * 9 + nc; let t = sq[ts]
                    if t == 0 { if !capturesOnly { out.append((s << 7) | ts) } }
                    else { if t >= oppMin && t <= oppMax { out.append((s << 7) | ts) }; break }
                    nc += 1
                }
            case pC:
                var nr = r - 1; var jumped = false
                while nr >= 0 {
                    let ts = nr * 9 + c; let t = sq[ts]
                    if !jumped {
                        if t == 0 { if !capturesOnly { out.append((s << 7) | ts) } }
                        else { jumped = true }
                    } else if t != 0 {
                        if t >= oppMin && t <= oppMax { out.append((s << 7) | ts) }
                        break
                    }
                    nr -= 1
                }
                nr = r + 1; jumped = false
                while nr < 10 {
                    let ts = nr * 9 + c; let t = sq[ts]
                    if !jumped {
                        if t == 0 { if !capturesOnly { out.append((s << 7) | ts) } }
                        else { jumped = true }
                    } else if t != 0 {
                        if t >= oppMin && t <= oppMax { out.append((s << 7) | ts) }
                        break
                    }
                    nr += 1
                }
                var nc = c - 1; jumped = false
                while nc >= 0 {
                    let ts = r * 9 + nc; let t = sq[ts]
                    if !jumped {
                        if t == 0 { if !capturesOnly { out.append((s << 7) | ts) } }
                        else { jumped = true }
                    } else if t != 0 {
                        if t >= oppMin && t <= oppMax { out.append((s << 7) | ts) }
                        break
                    }
                    nc -= 1
                }
                nc = c + 1; jumped = false
                while nc < 9 {
                    let ts = r * 9 + nc; let t = sq[ts]
                    if !jumped {
                        if t == 0 { if !capturesOnly { out.append((s << 7) | ts) } }
                        else { jumped = true }
                    } else if t != 0 {
                        if t >= oppMin && t <= oppMax { out.append((s << 7) | ts) }
                        break
                    }
                    nc += 1
                }
            case pP:
                if side == red {
                    if r > 0 { addMove(s, s - 9) }
                    if r <= 4 {
                        if c > 0 { addMove(s, s - 1) }
                        if c < 8 { addMove(s, s + 1) }
                    }
                } else {
                    if r < 9 { addMove(s, s + 9) }
                    if r >= 5 {
                        if c > 0 { addMove(s, s - 1) }
                        if c < 8 { addMove(s, s + 1) }
                    }
                }
            default: break
            }
        }
        return out
    }

    private func evaluate(_ fb: FastBoard, sideToMove: Int, advancedEval: Bool) -> Int {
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

    private func scoreMoves(_ fb: FastBoard, moves: [Int], side: Int, ply: Int, ttBestMove: Int, cfg: TierConfig) -> [Int] {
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

    private func pickNextMove(_ moves: inout [Int], scores: inout [Int], at index: Int) -> Int {
        var best = index
        for candidate in (index + 1)..<moves.count where scores[candidate] > scores[best] {
            best = candidate
        }
        moves.swapAt(index, best)
        scores.swapAt(index, best)
        return moves[index]
    }

    private func checkDeadline() -> Bool {
        searchNodes += 1
        if (searchNodes & 1023) == 0 && (nowMs() > searchDeadlineMs || Task.isCancelled) {
            searchAborted = true
        }
        return searchAborted
    }

    private func quiescence(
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

    private func mateAdjustedScore(_ score: Int, offset: Int) -> Int {
        if score >= mateScore - 500 { return score + offset }
        if score <= -mateScore + 500 { return score - offset }
        return score
    }

    private func hasNonPawnMaterial(_ fb: FastBoard, side: Int) -> Bool {
        let offset = side * 7
        return fb.sq.contains { piece in
            piece == pR + offset || piece == pC + offset || piece == pH + offset
        }
    }

    private func negamax(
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

    private func decodeMove(_ m: Int) -> Move {
        let from = m >> 7
        let to = m & 127
        return Move(fromR: from / 9, fromC: from % 9, toR: to / 9, toC: to % 9)
    }

    private func legacyBookNotation(_ notation: String) -> String {
        let chars = Array(notation)
        guard chars.count == 4,
              let oldPiece = ["K": "G", "A": "S", "E": "T", "H": "M", "R": "X", "C": "P", "P": "B"][String(chars[0])],
              let oldDirection = ["=": "-", "+": ".", "-": "/"][String(chars[2])] else {
            return notation
        }
        return "\(oldPiece)\(chars[1])\(oldDirection)\(chars[3])"
    }

    private func pickOpeningBookMove(_ board: [[Piece?]], side: Side, historyNotations: [String], useExpanded: Bool) -> Move? {
        guard historyNotations.count < 6 else { return nil }
        let key = historyNotations.map(legacyBookNotation).joined(separator: " ")
        var candidates = openingBook[key] ?? []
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

    static func boardKey(_ board: [[Piece?]], turn: Side) -> String {
        var s = turn.rawValue + ":"
        for r in 0..<10 {
            for c in 0..<9 {
                s += board[r][c]?.code ?? "."
            }
        }
        return s
    }

    private let coachTier = TierConfig(depth: 16, timeMs: 14000, noise: 0,   useBook: false, expandedBook: false,  useMvvLva: true,  useQSearch: true,  useKillers: true,  useHistory: true,  advancedEval: true,  useTT: true,  useNMP: true,  useCheckExt: true,  useLMR: true,  useAspiration: true,  checkQSearch: true)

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
