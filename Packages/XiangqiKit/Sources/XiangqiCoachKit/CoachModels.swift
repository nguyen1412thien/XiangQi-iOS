import Foundation
import XiangqiCore
import XiangqiEngine

public func cpToWinProbability(_ cp: Int) -> Double {
    1.0 / (1.0 + exp(-Double(cp) / 300.0))
}

public enum MoveCategory: String, Sendable, Codable {
    case excellent = "Rất hay"
    case good = "Tốt"
    case inaccuracy = "Hơi yếu"
    case mistake = "Sai lầm"
    case blunder = "Sai lầm nghiêm trọng"

    public static func classify(winProbBefore: Double, winProbAfter: Double, dropCp: Int, isExactBest: Bool) -> MoveCategory {
        if isExactBest || dropCp <= 15 { return .excellent }
        let wpDrop = max(0, winProbBefore - winProbAfter)
        if wpDrop <= 0.04 && dropCp <= 60 { return .good }
        if wpDrop <= 0.11 && dropCp <= 160 { return .inaccuracy }
        if wpDrop <= 0.24 && dropCp <= 380 { return .mistake }
        return .blunder
    }
}

public struct MoveVerdict: Sendable, Codable {
    public let winProbBefore: Double
    public let winProbAfter: Double
    public let dropCp: Int
    public let category: MoveCategory
    public let bestLine: PVLine
    public let playedLine: PVLine

    public init(
        winProbBefore: Double,
        winProbAfter: Double,
        dropCp: Int,
        category: MoveCategory,
        bestLine: PVLine,
        playedLine: PVLine
    ) {
        self.winProbBefore = winProbBefore
        self.winProbAfter = winProbAfter
        self.dropCp = dropCp
        self.category = category
        self.bestLine = bestLine
        self.playedLine = playedLine
    }
}

public struct CoachFacts: Sendable, Codable {
    public let sideToMove: Side
    public let openingName: String
    public let redMaterial: Double
    public let blackMaterial: Double
    public let bestLine: PVLine?
    public let secondLine: PVLine?
    public let lastMoveVerdict: MoveVerdict?
    public let tactics: [String]

    public init(
        sideToMove: Side,
        openingName: String,
        redMaterial: Double,
        blackMaterial: Double,
        bestLine: PVLine?,
        secondLine: PVLine?,
        lastMoveVerdict: MoveVerdict?,
        tactics: [String]
    ) {
        self.sideToMove = sideToMove
        self.openingName = openingName
        self.redMaterial = redMaterial
        self.blackMaterial = blackMaterial
        self.bestLine = bestLine
        self.secondLine = secondLine
        self.lastMoveVerdict = lastMoveVerdict
        self.tactics = tactics
    }
}
