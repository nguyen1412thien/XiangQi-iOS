import Foundation
import XiangqiCore

public struct ClassicalEvaluator: Evaluator, Sendable {
    private static let pawnMgPST: [Int] = [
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

    private static let pawnEgPST: [Int] = [
        10, 12, 14, 18, 20, 18, 14, 12, 10,
        24, 30, 40, 50, 54, 50, 40, 30, 24,
        22, 28, 36, 44, 46, 44, 36, 28, 22,
        20, 24, 30, 34, 36, 34, 30, 24, 20,
        14, 18, 22, 26, 28, 26, 22, 18, 14,
         6,  0, 12,  0, 14,  0, 12,  0,  6,
         4,  0,  6,  0, 12,  0,  6,  0,  4,
         0,  0,  0,  0,  0,  0,  0,  0,  0,
         0,  0,  0,  0,  0,  0,  0,  0,  0,
         0,  0,  0,  0,  0,  0,  0,  0,  0
    ]

    private static let horseMgPST: [Int] = [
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

    private static let horseEgPST: [Int] = [
         2,  8, 14, 12,  4, 12, 14,  8,  2,
         6, 14, 26, 18, 10, 18, 26, 14,  6,
        14, 16, 18, 22, 20, 22, 18, 16, 14,
        10, 22, 20, 24, 22, 24, 20, 22, 10,
         8, 18, 16, 20, 18, 20, 16, 18,  8,
         4, 12, 14, 14, 14, 14, 14, 12,  4,
         2,  6,  8,  8, 10,  8,  8,  6,  2,
         0,  2,  6,  6,  4,  6,  6,  2,  0,
        -2,  0,  2,  2, -4,  2,  2,  0, -2,
        -4, -6, -2, -2, -4, -2, -2, -6, -4
    ]

    private static let rookMgPST: [Int] = [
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

    private static let rookEgPST: [Int] = [
        16, 16, 16, 20, 18, 20, 16, 16, 16,
        18, 22, 22, 26, 26, 26, 22, 22, 18,
        14, 14, 16, 20, 20, 20, 16, 14, 14,
        14, 18, 18, 22, 22, 22, 18, 18, 14,
        14, 16, 16, 20, 20, 20, 16, 16, 14,
        12, 14, 14, 18, 18, 18, 14, 14, 12,
         8, 10, 10, 14, 14, 14, 10, 10,  8,
         6,  8,  8, 12, 12, 12,  8,  8,  6,
         4,  4,  6, 10,  8, 10,  6,  4,  4,
         0,  4,  4,  8,  8,  8,  4,  4,  0
    ]

    private static let cannonMgPST: [Int] = [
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

    private static let cannonEgPST: [Int] = [
         4,  2,  0, -6, -8, -6,  0,  2,  4,
         2,  2,  0, -4, -8, -4,  0,  2,  2,
         2,  2,  2, -4, -4, -4,  2,  2,  2,
         0,  2,  2,  4,  6,  4,  2,  2,  0,
         0,  2,  4,  4,  6,  4,  4,  2,  0,
         0,  2,  4,  4,  6,  4,  4,  2,  0,
         0,  0,  2,  4,  6,  4,  2,  0,  0,
         2,  0,  4,  4,  6,  4,  4,  0,  2,
         0,  0,  2,  4,  4,  4,  2,  0,  0,
        -2, -2,  0,  2,  4,  2,  0, -2, -2
    ]

    // King / Advisor / Elephant PSTs (for Red, rows 0...9)
    private static func palaceBonus(pt: UInt8, r: Int, c: Int, isRed: Bool) -> (mg: Int, eg: Int) {
        let rr = isRed ? r : (9 - r)
        switch pt {
        case 1: // King: prefer bottom rank & center
            let mgB = (rr == 9 ? 8 : (rr == 8 ? 0 : -10)) + (c == 4 ? 6 : 0)
            let egB = (rr == 8 ? 6 : 2) + (c == 4 ? 4 : -2)
            return (mgB, egB)
        case 2: // Advisor: prefer center (8,4)
            let b = (rr == 8 && c == 4) ? 14 : 4
            return (b, b)
        case 3: // Elephant: prefer center (7,4) and river bank (5,2)/(5,6)
            if rr == 7 && c == 4 { return (12, 10) }
            if rr == 5 { return (6, 4) }
            return (2, 2)
        default:
            return (0, 0)
        }
    }

    public init() {}

    public func evaluate(_ pos: Position) -> Int {
        var mg0 = pos.mg.0
        var mg1 = pos.mg.1
        var eg0 = pos.eg.0
        var eg1 = pos.eg.1

        var adv0 = 0, adv1 = 0
        var ele0 = 0, ele1 = 0
        var maj0 = 0, maj1 = 0
        var atk0 = 0, atk1 = 0
        var pawnCols0: UInt16 = 0
        var pawnCols1: UInt16 = 0
        var pawnCount0 = 0, pawnCount1 = 0
        var rook0a = -1, rook0b = -1
        var rook1a = -1, rook1b = -1

        let sq = pos.sq
        let phase = min(32, pos.phase)

        // Iterate Red piece list
        for idx in 0..<pos.pieceCount.0 {
            let s = pos.pieceSq[idx]
            let pt = sq[s]
            let r = s / 9
            let c = s % 9
            switch pt {
            case 1:
                let b = Self.palaceBonus(pt: 1, r: r, c: c, isRed: true)
                mg0 += b.mg; eg0 += b.eg
            case 2:
                adv0 += 1
                let b = Self.palaceBonus(pt: 2, r: r, c: c, isRed: true)
                mg0 += b.mg; eg0 += b.eg
            case 3:
                ele0 += 1
                let b = Self.palaceBonus(pt: 3, r: r, c: c, isRed: true)
                mg0 += b.mg; eg0 += b.eg
            case 4: // Horse
                mg0 += Self.horseMgPST[s]
                eg0 += Self.horseEgPST[s]
                var mob = 0
                if r >= 2 && sq[s - 9] == 0 {
                    if c >= 1 && sq[s - 19] > 7 || (c >= 1 && sq[s - 19] == 0) { mob += 1 }
                    if c <= 7 && (sq[s - 17] == 0 || sq[s - 17] > 7) { mob += 1 }
                }
                if r <= 7 && sq[s + 9] == 0 {
                    if c >= 1 && (sq[s + 17] == 0 || sq[s + 17] > 7) { mob += 1 }
                    if c <= 7 && (sq[s + 19] == 0 || sq[s + 19] > 7) { mob += 1 }
                }
                if c >= 2 && sq[s - 1] == 0 {
                    if r >= 1 && (sq[s - 11] == 0 || sq[s - 11] > 7) { mob += 1 }
                    if r <= 8 && (sq[s + 7] == 0 || sq[s + 7] > 7) { mob += 1 }
                }
                if c <= 6 && sq[s + 1] == 0 {
                    if r >= 1 && (sq[s - 7] == 0 || sq[s - 7] > 7) { mob += 1 }
                    if r <= 8 && (sq[s + 11] == 0 || sq[s + 11] > 7) { mob += 1 }
                }
                mg0 += (mob - 3) * 4
                eg0 += (mob - 3) * 4
                if c >= 2 && c <= 6 && r <= 3 { atk0 += 1 }
            case 5: // Rook
                mg0 += Self.rookMgPST[s]
                eg0 += Self.rookEgPST[s]
                maj0 += 2
                if rook0a < 0 { rook0a = s } else { rook0b = s }
                if r == 4 { mg0 += 14; eg0 += 10 }
                if c >= 2 && c <= 6 && r <= 3 {
                    atk0 += 1
                    if r <= 2 { mg0 += 14; eg0 += 12 }
                }
            case 6: // Cannon
                mg0 += Self.cannonMgPST[s] + (phase >= 18 ? 14 : 0)
                eg0 += Self.cannonEgPST[s] + (phase <= 10 ? -14 : 0)
                maj0 += 1
                if c == 4 {
                    mg0 += 22; eg0 += 10
                    if pos.kingSq.1 >= 0 && pos.kingSq.1 % 9 == 4 { mg0 += 16 }
                }
                if c >= 3 && c <= 5 && r <= 4 { atk0 += 1 }
                // Cannon mobility + screen bonus
                var cMob = 0
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    var nr = r + dr, nc = c + dc
                    var jumped = false
                    while nr >= 0 && nr < 10 && nc >= 0 && nc < 9 {
                        let t = sq[nr * 9 + nc]
                        if !jumped {
                            if t == 0 { cMob += 1 } else { jumped = true }
                        } else if t != 0 {
                            if t > 7 { cMob += 2 }
                            break
                        }
                        nr += dr; nc += dc
                    }
                }
                mg0 += (cMob - 5) * 2
            case 7: // Pawn
                pawnCount0 += 1
                mg0 += Self.pawnMgPST[s]
                eg0 += Self.pawnEgPST[s]
                pawnCols0 |= (1 << c)
                if r <= 4 {
                    var pMg = 75
                    var pEg = 110
                    if c > 0 && sq[s - 1] == 7 { pMg += 18; pEg += 26 }
                    if c >= 3 && c <= 5 && r <= 2 { pMg += 20; pEg += 30 }
                    mg0 += pMg; eg0 += pEg
                }
            default:
                break
            }
        }

        // Iterate Black piece list
        for idx in 16..<(16 + pos.pieceCount.1) {
            let s = pos.pieceSq[idx]
            let pt = sq[s] - 7
            let r = s / 9
            let c = s % 9
            let bs = (9 - r) * 9 + c
            switch pt {
            case 1:
                let b = Self.palaceBonus(pt: 1, r: r, c: c, isRed: false)
                mg1 += b.mg; eg1 += b.eg
            case 2:
                adv1 += 1
                let b = Self.palaceBonus(pt: 2, r: r, c: c, isRed: false)
                mg1 += b.mg; eg1 += b.eg
            case 3:
                ele1 += 1
                let b = Self.palaceBonus(pt: 3, r: r, c: c, isRed: false)
                mg1 += b.mg; eg1 += b.eg
            case 4:
                mg1 += Self.horseMgPST[bs]
                eg1 += Self.horseEgPST[bs]
                var mob = 0
                if r >= 2 && sq[s - 9] == 0 {
                    if c >= 1 && sq[s - 19] <= 7 { mob += 1 }
                    if c <= 7 && sq[s - 17] <= 7 { mob += 1 }
                }
                if r <= 7 && sq[s + 9] == 0 {
                    if c >= 1 && sq[s + 17] <= 7 { mob += 1 }
                    if c <= 7 && sq[s + 19] <= 7 { mob += 1 }
                }
                if c >= 2 && sq[s - 1] == 0 {
                    if r >= 1 && sq[s - 11] <= 7 { mob += 1 }
                    if r <= 8 && sq[s + 7] <= 7 { mob += 1 }
                }
                if c <= 6 && sq[s + 1] == 0 {
                    if r >= 1 && sq[s - 7] <= 7 { mob += 1 }
                    if r <= 8 && sq[s + 11] <= 7 { mob += 1 }
                }
                mg1 += (mob - 3) * 4
                eg1 += (mob - 3) * 4
                if c >= 2 && c <= 6 && r >= 6 { atk1 += 1 }
            case 5:
                mg1 += Self.rookMgPST[bs]
                eg1 += Self.rookEgPST[bs]
                maj1 += 2
                if rook1a < 0 { rook1a = s } else { rook1b = s }
                if r == 5 { mg1 += 14; eg1 += 10 }
                if c >= 2 && c <= 6 && r >= 6 {
                    atk1 += 1
                    if r >= 7 { mg1 += 14; eg1 += 12 }
                }
            case 6:
                mg1 += Self.cannonMgPST[bs] + (phase >= 18 ? 14 : 0)
                eg1 += Self.cannonEgPST[bs] + (phase <= 10 ? -14 : 0)
                maj1 += 1
                if c == 4 {
                    mg1 += 22; eg1 += 10
                    if pos.kingSq.0 >= 0 && pos.kingSq.0 % 9 == 4 { mg1 += 16 }
                }
                if c >= 3 && c <= 5 && r >= 5 { atk1 += 1 }
                var cMob = 0
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    var nr = r + dr, nc = c + dc
                    var jumped = false
                    while nr >= 0 && nr < 10 && nc >= 0 && nc < 9 {
                        let t = sq[nr * 9 + nc]
                        if !jumped {
                            if t == 0 { cMob += 1 } else { jumped = true }
                        } else if t != 0 {
                            if t <= 7 { cMob += 2 }
                            break
                        }
                        nr += dr; nc += dc
                    }
                }
                mg1 += (cMob - 5) * 2
            case 7:
                pawnCount1 += 1
                mg1 += Self.pawnMgPST[bs]
                eg1 += Self.pawnEgPST[bs]
                pawnCols1 |= (1 << c)
                if r >= 5 {
                    var pMg = 75
                    var pEg = 110
                    if c > 0 && sq[s - 1] == 14 { pMg += 18; pEg += 26 }
                    if c >= 3 && c <= 5 && r >= 7 { pMg += 20; pEg += 30 }
                    mg1 += pMg; eg1 += pEg
                }
            default:
                break
            }
        }

        @inline(__always)
        func scoreRook(_ s: Int, isRed: Bool) {
            guard s >= 0 else { return }
            let r = s / 9
            let c = s % 9
            let colBit: UInt16 = 1 << c
            let ownPawns = isRed ? pawnCols0 : pawnCols1
            let oppPawns = isRed ? pawnCols1 : pawnCols0
            var rMg = 0
            var rEg = 0
            if (ownPawns & colBit) == 0 {
                let open = (oppPawns & colBit) == 0
                let bonus = open ? 26 : 14
                rMg += bonus; rEg += bonus
            }
            var mob = 0
            var nr = r - 1
            while nr >= 0 { mob += 1; if sq[nr * 9 + c] != 0 { break }; nr -= 1 }
            nr = r + 1
            while nr < 10 { mob += 1; if sq[nr * 9 + c] != 0 { break }; nr += 1 }
            var nc = c - 1
            while nc >= 0 { mob += 1; if sq[r * 9 + nc] != 0 { break }; nc -= 1 }
            nc = c + 1
            while nc < 9 { mob += 1; if sq[r * 9 + nc] != 0 { break }; nc += 1 }
            rMg += (mob - 6) * 2
            rEg += (mob - 6) * 2
            if isRed { mg0 += rMg; eg0 += rEg } else { mg1 += rMg; eg1 += rEg }
        }

        scoreRook(rook0a, isRed: true)
        scoreRook(rook0b, isRed: true)
        scoreRook(rook1a, isRed: false)
        scoreRook(rook1b, isRed: false)

        let advShield0 = adv0 == 2 ? 28 : (adv0 == 0 ? -42 - maj1 * 8 : 0)
        let eleShield0 = ele0 == 2 ? 22 : (ele0 == 0 ? -18 : 0)
        let shield0 = advShield0 + eleShield0
        mg0 += shield0 - atk1 * 16
        eg0 += shield0 >> 1

        let advShield1 = adv1 == 2 ? 28 : (adv1 == 0 ? -42 - maj0 * 8 : 0)
        let eleShield1 = ele1 == 2 ? 22 : (ele1 == 0 ? -18 : 0)
        let shield1 = advShield1 + eleShield1
        mg1 += shield1 - atk0 * 16
        eg1 += shield1 >> 1

        if phase <= 14 && pos.kingSq.0 >= 0 && pos.kingSq.1 >= 0 && (pos.kingSq.0 % 9) == (pos.kingSq.1 % 9) {
            if maj0 > maj1 { eg0 += 14 }
            else if maj1 > maj0 { eg1 += 14 }
        }

        if pos.sideToMove == .red { mg0 += 10; eg0 += 8 } else { mg1 += 10; eg1 += 8 }

        let mgDiff = pos.sideToMove == .red ? (mg0 - mg1) : (mg1 - mg0)
        let egDiff = pos.sideToMove == .red ? (eg0 - eg1) : (eg1 - eg0)
        var score = (mgDiff * phase + egDiff * (32 - phase)) >> 5

        // Drawishness scaling in dead-draw endgames (no attacking pieces, no pawns)
        if maj0 == 0 && maj1 == 0 && pawnCount0 == 0 && pawnCount1 == 0 {
            score >>= 3
        } else if maj0 == 0 && maj1 == 0 && (pawnCount0 + pawnCount1) <= 1 {
            score = (score * 3) >> 2
        }

        return score
    }
}
