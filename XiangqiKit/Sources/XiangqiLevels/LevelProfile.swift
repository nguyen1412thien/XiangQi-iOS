import Foundation
import XiangqiCore
import XiangqiEngine

public struct LevelProfile: Sendable, Codable {
    public let level: Int
    public let depth: Int
    public let timeMs: Int
    public let multiPV: Int
    public let threads: Int
    public let temperatureCp: Double
    public let maxDropCp: Int?
    public let useBook: Bool
    public let expandedBook: Bool

    public init(
        level: Int,
        depth: Int,
        timeMs: Int,
        multiPV: Int,
        threads: Int,
        temperatureCp: Double,
        maxDropCp: Int?,
        useBook: Bool,
        expandedBook: Bool
    ) {
        self.level = level
        self.depth = depth
        self.timeMs = timeMs
        self.multiPV = multiPV
        self.threads = threads
        self.temperatureCp = temperatureCp
        self.maxDropCp = maxDropCp
        self.useBook = useBook
        self.expandedBook = expandedBook
    }

    public static func profile(for level: Int) -> LevelProfile {
        let clamped = max(1, min(10, level == 0 ? 5 : level))
        switch clamped {
        case 1:
            return LevelProfile(level: 1, depth: 2, timeMs: 150, multiPV: 4, threads: 1, temperatureCp: 180, maxDropCp: nil, useBook: false, expandedBook: false)
        case 2:
            return LevelProfile(level: 2, depth: 3, timeMs: 250, multiPV: 4, threads: 1, temperatureCp: 130, maxDropCp: nil, useBook: false, expandedBook: false)
        case 3:
            return LevelProfile(level: 3, depth: 3, timeMs: 350, multiPV: 4, threads: 1, temperatureCp: 90, maxDropCp: nil, useBook: false, expandedBook: false)
        case 4:
            return LevelProfile(level: 4, depth: 4, timeMs: 500, multiPV: 3, threads: 1, temperatureCp: 60, maxDropCp: 450, useBook: true, expandedBook: false)
        case 5:
            return LevelProfile(level: 5, depth: 5, timeMs: 800, multiPV: 3, threads: 1, temperatureCp: 38, maxDropCp: 450, useBook: true, expandedBook: false)
        case 6:
            return LevelProfile(level: 6, depth: 6, timeMs: 1200, multiPV: 3, threads: 1, temperatureCp: 22, maxDropCp: 450, useBook: true, expandedBook: false)
        case 7:
            return LevelProfile(level: 7, depth: 8, timeMs: 1500, multiPV: 1, threads: 1, temperatureCp: 0, maxDropCp: nil, useBook: true, expandedBook: false)
        case 8:
            return LevelProfile(level: 8, depth: 10, timeMs: 2200, multiPV: 1, threads: 1, temperatureCp: 0, maxDropCp: nil, useBook: true, expandedBook: false)
        case 9:
            return LevelProfile(level: 9, depth: 12, timeMs: 3200, multiPV: 2, threads: 2, temperatureCp: 0, maxDropCp: nil, useBook: true, expandedBook: false)
        default:
            return LevelProfile(level: 10, depth: 16, timeMs: 4500, multiPV: 1, threads: 2, temperatureCp: 0, maxDropCp: nil, useBook: true, expandedBook: true)
        }
    }

    public static func chooseMove(
        engine: any SearchEngine,
        pos: Position,
        historyHashes: [UInt64],
        historyNotations: [String],
        level: Int
    ) -> Move? {
        let cfg = profile(for: level)
        if cfg.useBook {
            let board = pos.toBoard()
            if let bookMove = OpeningBook.pickMove(
                board: board,
                side: pos.sideToMove,
                historyNotations: historyNotations,
                useExpanded: cfg.expandedBook
            ) {
                return bookMove
            }
        }

        let limits = SearchLimits(
            depth: cfg.depth,
            nodes: nil,
            moveTimeMs: cfg.timeMs,
            multiPV: cfg.multiPV,
            threads: cfg.threads,
            noiseCp: 0,
            allowAspiration: cfg.level >= 7,
            allowEarlyExit: cfg.level < 8,
            earlyExitMinDepth: 5
        )
        guard let info = engine.search(pos, historyHashes: historyHashes, limits: limits),
              let best = info.lines.first else {
            return nil
        }

        guard cfg.multiPV > 1, cfg.temperatureCp > 0, info.lines.count > 1 else {
            return best.move
        }

        let bestScore = best.score.rawCP
        let filtered: [PVLine]
        if let maxDrop = cfg.maxDropCp {
            let valid = info.lines.filter { bestScore - $0.score.rawCP <= maxDrop }
            filtered = valid.isEmpty ? [best] : valid
        } else {
            filtered = info.lines
        }

        // Softmax sampling over score differences
        let weights = filtered.map { line -> Double in
            let diff = Double(line.score.rawCP - bestScore)
            return exp(max(-30.0, diff / cfg.temperatureCp))
        }
        let total = weights.reduce(0, +)
        guard total > 0 else { return best.move }
        var r = Double.random(in: 0..<total)
        for (idx, w) in weights.enumerated() {
            r -= w
            if r <= 0 {
                return filtered[idx].move
            }
        }
        return filtered.last?.move ?? best.move
    }
}
