import Foundation

extension XiangqiSearch {
    func isKingAttacked(_ fb: FastBoard, side: Int) -> Bool {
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

    func generatePseudoMoves(_ fb: FastBoard, side: Int, capturesOnly: Bool) -> [Int] {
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
}
