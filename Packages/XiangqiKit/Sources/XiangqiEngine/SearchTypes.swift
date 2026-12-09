import Foundation
import XiangqiCore

public enum SearchScore: Sendable, Equatable, Codable {
    case cp(Int)
    case mate(plies: Int)

    public var rawCP: Int {
        switch self {
        case .cp(let v):
            return v
        case .mate(let plies):
            return plies >= 0 ? (90_000 - plies) : (-90_000 - plies)
        }
    }

    public var isMate: Bool {
        if case .mate = self { return true }
        return false
    }

    public static func fromRawScore(_ score: Int) -> SearchScore {
        if score >= 89_000 {
            return .mate(plies: max(1, 90_000 - score))
        }
        if score <= -89_000 {
            return .mate(plies: -max(1, 90_000 + score))
        }
        return .cp(score)
    }
}

public struct SearchLimits: Sendable {
    public var depth: Int
    public var nodes: UInt64?
    public var moveTimeMs: Int?
    public var multiPV: Int
    public var threads: Int
    public var noiseCp: Int
    public var allowAspiration: Bool
    public var allowEarlyExit: Bool
    public var earlyExitMinDepth: Int

    public init(
        depth: Int = 16,
        nodes: UInt64? = nil,
        moveTimeMs: Int? = nil,
        multiPV: Int = 1,
        threads: Int = 1,
        noiseCp: Int = 0,
        allowAspiration: Bool = true,
        allowEarlyExit: Bool = false,
        earlyExitMinDepth: Int = 9
    ) {
        self.depth = depth
        self.nodes = nodes
        self.moveTimeMs = moveTimeMs
        self.multiPV = max(1, multiPV)
        self.threads = max(1, threads)
        self.noiseCp = max(0, noiseCp)
        self.allowAspiration = allowAspiration
        self.allowEarlyExit = allowEarlyExit
        self.earlyExitMinDepth = earlyExitMinDepth
    }
}

public struct PVLine: Sendable, Codable {
    public let move: Move
    public let score: SearchScore
    public let depth: Int
    public let pv: [Move]

    public init(move: Move, score: SearchScore, depth: Int, pv: [Move]) {
        self.move = move
        self.score = score
        self.depth = depth
        self.pv = pv
    }
}

public struct SearchInfo: Sendable {
    public let depth: Int
    public let nodes: UInt64
    public let nps: Int
    public let timeMs: Int
    public let lines: [PVLine]

    public init(depth: Int, nodes: UInt64, nps: Int, timeMs: Int, lines: [PVLine]) {
        self.depth = depth
        self.nodes = nodes
        self.nps = nps
        self.timeMs = timeMs
        self.lines = lines
    }
}

public protocol SearchEngine: AnyObject, Sendable {
    func search(_ pos: Position, historyHashes: [UInt64], limits: SearchLimits) -> SearchInfo?
    func evaluateSingleMove(_ pos: Position, move: Move, historyHashes: [UInt64], depth: Int, timeMs: Int) -> PVLine?
    func stop()
    func newGame()
}
