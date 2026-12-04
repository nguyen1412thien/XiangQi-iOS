import Foundation

// Each request owns its search state, like Mobile's per-request worker.
final class XiangqiSearch {

    let empty = 0
    let pK = 1, pA = 2, pE = 3, pH = 4, pR = 5, pC = 6, pP = 7
    let red = 0, black = 1

    let mgVal = [0, 10000, 200, 200, 400, 900, 460, 100]
    let egVal = [0, 10000, 210, 200, 440, 950, 410, 130]
    let phaseWeight = [0, 0, 0, 0, 2, 4, 2, 0]

    let mateScore = 90000
    let inf = 200000
    let maxPly = 64

    // Piece-Square Tables (for Red, flipped vertically for Black)
    let pawnPST: [Int] = [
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

    let horsePST: [Int] = [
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

    let rookPST: [Int] = [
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

    let cannonPST: [Int] = [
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

    var pst = [Int](repeating: 0, count: 15 * 90)
    var zobristHi = [UInt32](repeating: 0, count: 15 * 90)
    var zobristSideHi: UInt32 = 0
    var zobristSideLo: UInt32 = 0
    var zobristLo = [UInt32](repeating: 0, count: 15 * 90)

    let ttSize = 1 << 16
    var ttMask: Int { ttSize - 1 }
    let ttExact: UInt8 = 0
    let ttLower: UInt8 = 1
    let ttUpper: UInt8 = 2
    var ttKeyHi = [UInt32](repeating: 0, count: 1 << 16)
    var ttKeyLo = [UInt32](repeating: 0, count: 1 << 16)
    var ttDepth = [Int](repeating: 0, count: 1 << 16)
    var ttFlag = [UInt8](repeating: 0, count: 1 << 16)
    var ttScore = [Int](repeating: 0, count: 1 << 16)
    var ttMove = [Int](repeating: 0, count: 1 << 16)

    var killers = [Int](repeating: 0, count: 64 * 2)
    var historyTable = [Int](repeating: 0, count: 2 * 8100)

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

    let tiers: [Int: TierConfig] = [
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

    let openingBook: [String: [String]] = [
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

    let expandedBook: [String: [String]] = [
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

    var searchNodes = 0
    var searchAborted = false
    var searchDeadlineMs: UInt64 = 0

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

    func pieceID(_ piece: Piece?) -> Int {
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

    func nowMs() -> UInt64 {
        DispatchTime.now().uptimeNanoseconds / 1_000_000
    }

    let coachTier = TierConfig(depth: 16, timeMs: 14000, noise: 0,   useBook: false, expandedBook: false,  useMvvLva: true,  useQSearch: true,  useKillers: true,  useHistory: true,  advancedEval: true,  useTT: true,  useNMP: true,  useCheckExt: true,  useLMR: true,  useAspiration: true,  checkQSearch: true)
}
