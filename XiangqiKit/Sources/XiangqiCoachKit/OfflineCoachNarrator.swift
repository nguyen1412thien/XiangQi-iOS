import Foundation
import XiangqiCore

public enum OfflineCoachNarrator {
    public static func narrate(facts: CoachFacts, board: [[Piece?]]) -> String {
        var lines: [String] = []
        lines.append("Thế trận: **\(facts.openingName)** (Đỏ \(CoachTactics.formatNum(facts.redMaterial)) – Đen \(CoachTactics.formatNum(facts.blackMaterial))).")

        if let best = facts.bestLine {
            let bestNote = XiangqiEngine.toNotation(boardBefore: board, move: best.move)
            let scoreText = CoachTactics.scoreSummary(best.score.rawCP, side: facts.sideToMove)
            lines.append("- Đánh giá (độ sâu \(best.depth)): **\(scoreText)**.")
            if !bestNote.isEmpty {
                lines.append("- Gợi ý: **\(bestNote)**.")
            }
            let pvText = CoachTactics.formatPV(best.pv, startingBoard: board)
            if !pvText.isEmpty && best.pv.count > 1 {
                lines.append("- Biến chính: `\(pvText)`.")
            }
        }

        if let alt = facts.secondLine, let best = facts.bestLine, abs(best.score.rawCP - alt.score.rawCP) <= 80 {
            let altNote = XiangqiEngine.toNotation(boardBefore: board, move: alt.move)
            if !altNote.isEmpty {
                lines.append("- Phương án 2: **\(altNote)** (\(CoachTactics.scoreSummary(alt.score.rawCP, side: facts.sideToMove))).")
            }
        }

        if !facts.tactics.isEmpty {
            lines.append("- Chiến thuật: \(facts.tactics.prefix(2).joined(separator: "; ")).")
        }

        return lines.joined(separator: "\n")
    }
}
