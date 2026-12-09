import Foundation
import XiangqiCore

public enum CoachTactics {
    public static func formatNum(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(v))" : String(format: "%.1f", v)
    }

    public static func formatScore(_ score: Int) -> String {
        formatNum(Double(abs(score)) / 100.0)
    }

    public static func scoreSummary(_ score: Int, side: Side) -> String {
        if score >= 89_000 {
            let plies = max(1, 90_000 - score)
            let moves = (plies + 1) / 2
            return "\(side.displayName) có sát cục trong \(moves) nước"
        }
        if score <= -89_000 {
            let plies = max(1, 90_000 + score)
            let moves = (plies + 1) / 2
            return "\(side.opposite.displayName) có sát cục trong \(moves) nước"
        }
        let absScore = abs(score)
        if absScore <= 45 {
            return "Thế trận cân bằng"
        }
        let leader = score > 0 ? side.displayName : side.opposite.displayName
        let pts = "+\(formatScore(score))"
        if absScore <= 150 {
            return "\(leader) ưu nhẹ (\(pts))"
        }
        if absScore <= 400 {
            return "\(leader) ưu thế rõ (\(pts))"
        }
        return "\(leader) thắng thế lớn (\(pts))"
    }

    public static func moveQualityLabel(drop: Int, isExactBest: Bool) -> String {
        if isExactBest || drop <= 15 { return "Rất hay" }
        if drop <= 60 { return "Tốt" }
        if drop <= 160 { return "Hơi yếu" }
        if drop <= 380 { return "Sai lầm" }
        return "Sai lầm nghiêm trọng"
    }

    public static func evaluateMaterial(_ board: [[Piece?]]) -> (red: Double, black: Double, diff: Double) {
        var red = 0.0
        var black = 0.0
        for r in 0..<10 {
            for c in 0..<9 {
                guard let p = board[r][c], p.type != .king else { continue }
                if p.side == .red { red += p.materialValue }
                else { black += p.materialValue }
            }
        }
        let diff = ((red - black) * 10).rounded() / 10
        return (red, black, diff)
    }

    public static func formatPV(_ pv: [Move], startingBoard: [[Piece?]], maxMoves: Int = 8) -> String {
        guard !pv.isEmpty else { return "" }
        var cur = startingBoard
        var notes: [String] = []
        for move in pv.prefix(maxMoves) {
            guard let mover = cur[move.fromR][move.fromC],
                  XiangqiEngine.getLegalMoves(cur, side: mover.side).contains(move) else { break }
            let note = XiangqiEngine.toNotation(boardBefore: cur, move: move)
            notes.append(note)
            cur = XiangqiEngine.applyMove(cur, move: move)
        }
        return notes.joined(separator: " → ")
    }

    public static func tacticalObservations(board: [[Piece?]], side: Side) -> [String] {
        var notes: [String] = []
        let opp = side.opposite

        if XiangqiEngine.isInCheck(board, side: side) {
            notes.append("Tướng **\(side.displayName)** đang bị chiếu")
        }

        var ownAdvisors = 0
        var ownElephants = 0
        var unmovedRooks = 0
        var oppMajorCount = 0
        var blockedHorses = 0
        var hasCentralCannon = false
        var dangerousEnemyPawns = 0
        var ownMajorSquares: [(r: Int, c: Int, piece: Piece)] = []
        var oppMajorSquares: [(r: Int, c: Int, piece: Piece)] = []
        let homeRow = side == .red ? 9 : 0

        for r in 0..<10 {
            for c in 0..<9 {
                guard let p = board[r][c] else { continue }
                if p.side == side {
                    switch p.type {
                    case .advisor:
                        ownAdvisors += 1
                    case .elephant:
                        ownElephants += 1
                    case .cannon where c == 4:
                        hasCentralCannon = true
                        ownMajorSquares.append((r, c, p))
                    case .horse:
                        var blocked = 0
                        if r > 0 && board[r - 1][c] != nil { blocked += 1 }
                        if r < 9 && board[r + 1][c] != nil { blocked += 1 }
                        if c > 0 && board[r][c - 1] != nil { blocked += 1 }
                        if c < 8 && board[r][c + 1] != nil { blocked += 1 }
                        if blocked >= 2 { blockedHorses += 1 }
                        ownMajorSquares.append((r, c, p))
                    case .rook:
                        if r == homeRow && (c == 0 || c == 8) { unmovedRooks += 1 }
                        ownMajorSquares.append((r, c, p))
                    case .cannon:
                        ownMajorSquares.append((r, c, p))
                    default:
                        break
                    }
                } else {
                    switch p.type {
                    case .rook, .cannon, .horse:
                        oppMajorCount += 1
                        oppMajorSquares.append((r, c, p))
                    case .pawn:
                        let deep = opp == .red ? (r <= 3 && (2...6).contains(c)) : (r >= 6 && (2...6).contains(c))
                        if deep { dangerousEnemyPawns += 1 }
                    default:
                        break
                    }
                }
            }
        }

        if ownAdvisors < 2 && oppMajorCount >= 2 {
            notes.append("Tướng \(side.displayName) khuyết Sĩ (\(ownAdvisors)/2) khi đối phương còn quân công mạnh")
        }
        if ownElephants < 2 && oppMajorCount >= 2 {
            notes.append("Tướng \(side.displayName) khuyết Tượng (\(ownElephants)/2)")
        }
        if unmovedRooks == 2 {
            notes.append("Cả 2 Xe \(side.displayName) chưa xuất động")
        }
        if hasCentralCannon {
            notes.append("Đang có **Pháo đầu** kiểm soát trung lộ")
        }
        if blockedHorses > 0 {
            notes.append("Có \(blockedHorses) Mã bị cản chân nhiều hướng")
        }
        if dangerousEnemyPawns > 0 {
            notes.append("Đối phương có \(dangerousEnemyPawns) Tốt qua sông áp sát cung")
        }

        let oppMoves = XiangqiEngine.getLegalMoves(board, side: opp)
        var ownThreatCount = 0
        for item in ownMajorSquares where ownThreatCount < 2 {
            let attacks = oppMoves.filter { $0.toR == item.r && $0.toC == item.c }
            for attack in attacks {
                guard let attacker = board[attack.fromR][attack.fromC] else { continue }
                let afterCapture = XiangqiEngine.applyMove(board, move: attack)
                let canRecapture = XiangqiEngine.getLegalMoves(afterCapture, side: side)
                    .contains { $0.toR == item.r && $0.toC == item.c }
                if !canRecapture || attacker.materialValue < item.piece.materialValue {
                    notes.append("Cảnh báo: **\(item.piece.vietnameseName)** đang bị uy hiếp (\(canRecapture ? "nguy cơ lỗ chất" : "không có quân bảo vệ"))")
                    ownThreatCount += 1
                    break
                }
            }
        }

        let ownMoves = XiangqiEngine.getLegalMoves(board, side: side)
        for item in oppMajorSquares {
            let attacks = ownMoves.filter { $0.toR == item.r && $0.toC == item.c }
            var found = false
            for attack in attacks {
                guard let attacker = board[attack.fromR][attack.fromC] else { continue }
                let afterCapture = XiangqiEngine.applyMove(board, move: attack)
                let canRecapture = XiangqiEngine.getLegalMoves(afterCapture, side: opp)
                    .contains { $0.toR == item.r && $0.toC == item.c }
                if !canRecapture || attacker.materialValue < item.piece.materialValue {
                    notes.append("Cơ hội: có thể ăn **\(item.piece.vietnameseName)** của \(opp.displayName)")
                    found = true
                    break
                }
            }
            if found { break }
        }

        return notes
    }
}
