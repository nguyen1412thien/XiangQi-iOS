import Foundation

public enum TTFlag: UInt8, Sendable {
    case empty = 0
    case exact = 1
    case lower = 2
    case upper = 3
}

public struct TTProbeResult: Sendable {
    public let hit: Bool
    public let move: Int32
    public let score: Int
    public let depth: Int
    public let flag: TTFlag
    public let staticEval: Int?
}

/// 4-slot bucket Transposition Table with 64-bit keys, generation aging, and staticEval caching.
/// Thread-safe via NSLock-free benign/atomic-free? No, for Lazy SMP in Swift 6,
/// we use an array of buckets with per-stripe os_unfair_lock / NSLock or a single flat array
/// protected by striped NSLocks so there are zero data races.
public final class TranspositionTable: @unchecked Sendable {
    private struct Slot {
        var key: UInt64 = 0
        var move: Int32 = 0
        var score: Int32 = 0
        var staticEval: Int16 = 0
        var depth: Int16 = -1
        var flag: UInt8 = 0
        var gen: UInt8 = 0
        var hasStaticEval: Bool = false
    }

    private static let slotsPerBucket = 4
    private static let stripeCount = 64

    private let bucketCount: Int
    private let bucketMask: Int
    private var slots: [Slot]
    private var locks: [NSLock]
    private var generation: UInt8 = 1

    public init(megabytes: Int = 16) {
        let bytesPerBucket = MemoryLayout<Slot>.stride * Self.slotsPerBucket
        let targetBuckets = max(1024, (megabytes * 1024 * 1024) / max(1, bytesPerBucket))
        var pow2 = 1
        while pow2 * 2 <= targetBuckets { pow2 *= 2 }
        self.bucketCount = pow2
        self.bucketMask = pow2 - 1
        self.slots = [Slot](repeating: Slot(), count: pow2 * Self.slotsPerBucket)
        self.locks = (0..<Self.stripeCount).map { _ in NSLock() }
    }

    public func newGeneration() {
        for lock in locks { lock.lock() }
        defer { for lock in locks { lock.unlock() } }
        generation &+= 1
        if generation == 0 {
            for i in 0..<slots.count {
                slots[i].gen = 0
                slots[i].depth = -1
                slots[i].flag = 0
            }
            generation = 1
        }
    }

    public func clear() {
        for lock in locks { lock.lock() }
        for i in 0..<slots.count {
            slots[i] = Slot()
        }
        generation = 1
        for lock in locks { lock.unlock() }
    }

    @inline(__always)
    public func probe(key: UInt64) -> TTProbeResult {
        let bucket = Int(truncatingIfNeeded: key) & bucketMask
        let lock = locks[bucket & (Self.stripeCount - 1)]
        lock.lock()
        let base = bucket * Self.slotsPerBucket
        for i in 0..<Self.slotsPerBucket {
            let s = slots[base + i]
            if s.flag != 0 && s.key == key {
                let res = TTProbeResult(
                    hit: true,
                    move: s.move,
                    score: Int(s.score),
                    depth: Int(s.depth),
                    flag: TTFlag(rawValue: s.flag) ?? .empty,
                    staticEval: s.hasStaticEval ? Int(s.staticEval) : nil
                )
                lock.unlock()
                return res
            }
        }
        lock.unlock()
        return TTProbeResult(hit: false, move: 0, score: 0, depth: -1, flag: .empty, staticEval: nil)
    }

    @inline(__always)
    public func store(
        key: UInt64,
        move: Int32,
        score: Int,
        staticEval: Int?,
        depth: Int,
        flag: TTFlag
    ) {
        let bucket = Int(truncatingIfNeeded: key) & bucketMask
        let lock = locks[bucket & (Self.stripeCount - 1)]
        lock.lock()
        let base = bucket * Self.slotsPerBucket
        let curGen = generation

        var replaceIdx = base
        var lowestPriority = Int.max

        for i in 0..<Self.slotsPerBucket {
            let idx = base + i
            let s = slots[idx]
            if s.flag == 0 || s.key == key {
                replaceIdx = idx
                break
            }
            let agePenalty = s.gen != curGen ? 1000 : 0
            let priority = Int(s.depth) - agePenalty
            if priority < lowestPriority {
                lowestPriority = priority
                replaceIdx = idx
            }
        }

        let existing = slots[replaceIdx]
        if existing.key == key && existing.flag != 0 && existing.gen == curGen && Int(existing.depth) > depth && flag != .exact {
            // Keep deeper entry from same generation unless new is exact
            if move != 0 && existing.move == 0 {
                slots[replaceIdx].move = move
            }
            lock.unlock()
            return
        }

        var nextMove = move
        if nextMove == 0 && existing.key == key {
            nextMove = existing.move
        }
        let clampedEval: Int16 = staticEval.map { Int16(max(-30_000, min(30_000, $0))) } ?? 0
        slots[replaceIdx] = Slot(
            key: key,
            move: nextMove,
            score: Int32(score),
            staticEval: clampedEval,
            depth: Int16(depth),
            flag: flag.rawValue,
            gen: curGen,
            hasStaticEval: staticEval != nil
        )
        lock.unlock()
    }
}
