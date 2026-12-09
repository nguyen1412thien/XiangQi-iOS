import Foundation

private enum PositionTables {
    static let mgVal: [Int] = [0, 10000, 200, 200, 400, 900, 460, 100]
    static let egVal: [Int] = [0, 10000, 210, 200, 440, 950, 410, 130]
    static let phaseWeight: [Int] = [0, 0, 0, 0, 2, 4, 2, 0]

    static let zobristPiece: [UInt64] = {
        var arr = [UInt64](repeating: 0, count: 15 * 90)
        var state: UInt64 = 0x9E3779B97F4A7C15
        func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
        for i in 90..<(15 * 90) {
            arr[i] = next()
        }
        return arr
    }()

    static let zobristSide: UInt64 = 0xD6E8FEB86659FD93
}

public enum FENError: Error, Sendable {
    case invalidFormat
    case invalidRankCount
    case invalidSquareCount
    case invalidPiece(Character)
    case missingKing
}

public struct Position: Sendable {
    public static let empty: UInt8 = 0

    public struct Undo: Sendable {
        public let captured: UInt8
        public let capturedListIdx: Int
        public let prevZobrist: UInt64
        public let prevMg: (Int, Int)
        public let prevEg: (Int, Int)
        public let prevPhase: Int
        public let prevKingSq: (Int, Int)
    }

    public var sq: [UInt8]
    public var pieceSq: [Int]
    public var pieceCount: (Int, Int)
    private var sqToListIdx: [Int]
    public var kingSq: (Int, Int)
    public var sideToMove: Side
    public var zobrist: UInt64
    public var mg: (Int, Int)
    public var eg: (Int, Int)
    public var phase: Int

    @inline(__always)
    public static func pieceCode(_ piece: Piece?) -> UInt8 {
        guard let piece else { return empty }
        let base: UInt8 = switch piece.type {
        case .king: 1
        case .advisor: 2
        case .elephant: 3
        case .horse: 4
        case .rook: 5
        case .cannon: 6
        case .pawn: 7
        }
        return piece.side == .red ? base : (base + 7)
    }

    @inline(__always)
    public static func piece(from code: UInt8) -> Piece? {
        guard code != empty else { return nil }
        let isRed = code <= 7
        let ptCode = isRed ? code : (code - 7)
        let type: PieceType = switch ptCode {
        case 1: .king
        case 2: .advisor
        case 3: .elephant
        case 4: .horse
        case 5: .rook
        case 6: .cannon
        default: .pawn
        }
        return Piece(side: isRed ? .red : .black, type: type)
    }

    @inline(__always)
    public static func packMove(fromR: Int, fromC: Int, toR: Int, toC: Int) -> Int32 {
        Int32(((fromR * 9 + fromC) << 7) | (toR * 9 + toC))
    }

    @inline(__always)
    public static func packMove(_ move: Move) -> Int32 {
        packMove(fromR: move.fromR, fromC: move.fromC, toR: move.toR, toC: move.toC)
    }

    @inline(__always)
    public static func unpackMove(_ packed: Int32) -> Move {
        let m = Int(packed)
        let from = m >> 7
        let to = m & 127
        return Move(fromR: from / 9, fromC: from % 9, toR: to / 9, toC: to % 9)
    }

    public init(board: [[Piece?]], sideToMove: Side) {
        self.sq = [UInt8](repeating: 0, count: 90)
        self.pieceSq = [Int](repeating: -1, count: 32)
        self.pieceCount = (0, 0)
        self.sqToListIdx = [Int](repeating: -1, count: 90)
        self.kingSq = (-1, -1)
        self.sideToMove = sideToMove
        self.zobrist = sideToMove == .black ? PositionTables.zobristSide : 0
        self.mg = (0, 0)
        self.eg = (0, 0)
        self.phase = 0

        for r in 0..<10 {
            for c in 0..<9 {
                let s = r * 9 + c
                let code = Self.pieceCode(board[r][c])
                guard code != Self.empty else { continue }
                sq[s] = code
                let isRed = code <= 7
                let pt = Int(isRed ? code : (code - 7))
                if isRed {
                    let idx = pieceCount.0
                    if idx < 16 {
                        pieceSq[idx] = s
                        sqToListIdx[s] = idx
                        pieceCount.0 = idx + 1
                    }
                    if pt == 1 { kingSq.0 = s }
                    mg.0 += PositionTables.mgVal[pt]
                    eg.0 += PositionTables.egVal[pt]
                } else {
                    let idx = 16 + pieceCount.1
                    if pieceCount.1 < 16 {
                        pieceSq[idx] = s
                        sqToListIdx[s] = idx
                        pieceCount.1 += 1
                    }
                    if pt == 1 { kingSq.1 = s }
                    mg.1 += PositionTables.mgVal[pt]
                    eg.1 += PositionTables.egVal[pt]
                }
                phase += PositionTables.phaseWeight[pt]
                zobrist ^= PositionTables.zobristPiece[Int(code) * 90 + s]
            }
        }
    }

    public init(fen: String) throws {
        let parts = fen.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 1 else { throw FENError.invalidFormat }
        let ranks = parts[0].split(separator: "/")
        guard ranks.count == 10 else { throw FENError.invalidRankCount }

        var board = Array(repeating: Array<Piece?>(repeating: nil, count: 9), count: 10)
        for (r, rank) in ranks.enumerated() {
            var c = 0
            for ch in rank {
                if let digit = ch.wholeNumberValue, digit >= 1 && digit <= 9 {
                    c += digit
                } else {
                    guard c < 9 else { throw FENError.invalidSquareCount }
                    let side: Side = ch.isUppercase ? .red : .black
                    let type: PieceType
                    switch ch.lowercased() {
                    case "k": type = .king
                    case "a": type = .advisor
                    case "b", "e": type = .elephant
                    case "n", "h": type = .horse
                    case "r": type = .rook
                    case "c": type = .cannon
                    case "p": type = .pawn
                    default: throw FENError.invalidPiece(ch)
                    }
                    board[r][c] = Piece(side: side, type: type)
                    c += 1
                }
            }
            guard c == 9 else { throw FENError.invalidSquareCount }
        }

        let turn: Side = (parts.count >= 2 && parts[1] == "b") ? .black : .red
        self.init(board: board, sideToMove: turn)
        if kingSq.0 < 0 || kingSq.1 < 0 {
            throw FENError.missingKing
        }
    }

    public func toBoard() -> [[Piece?]] {
        var b = Array(repeating: Array<Piece?>(repeating: nil, count: 9), count: 10)
        for s in 0..<90 {
            let code = sq[s]
            if code != Self.empty {
                b[s / 9][s % 9] = Self.piece(from: code)
            }
        }
        return b
    }

    public func toFEN() -> String {
        XiangqiEngine.toFEN(toBoard(), turn: sideToMove)
    }

    @inline(__always)
    public mutating func makeMove(_ packed: Int32) -> Undo {
        let m = Int(packed)
        let from = m >> 7
        let to = m & 127
        let moving = sq[from]
        let captured = sq[to]
        let capturedListIdx = captured != Self.empty ? sqToListIdx[to] : -1

        let undo = Undo(
            captured: captured,
            capturedListIdx: capturedListIdx,
            prevZobrist: zobrist,
            prevMg: mg,
            prevEg: eg,
            prevPhase: phase,
            prevKingSq: kingSq
        )

        zobrist ^= PositionTables.zobristPiece[Int(moving) * 90 + from]
        zobrist ^= PositionTables.zobristPiece[Int(moving) * 90 + to]
        zobrist ^= PositionTables.zobristSide

        if captured != Self.empty {
            zobrist ^= PositionTables.zobristPiece[Int(captured) * 90 + to]
            let capIsRed = captured <= 7
            let capPt = Int(capIsRed ? captured : (captured - 7))
            if capIsRed {
                mg.0 -= PositionTables.mgVal[capPt]
                eg.0 -= PositionTables.egVal[capPt]
                let lastIdx = pieceCount.0 - 1
                pieceCount.0 = lastIdx
                if capturedListIdx >= 0 && capturedListIdx != lastIdx {
                    let movedSq = pieceSq[lastIdx]
                    pieceSq[capturedListIdx] = movedSq
                    sqToListIdx[movedSq] = capturedListIdx
                }
                pieceSq[lastIdx] = -1
            } else {
                mg.1 -= PositionTables.mgVal[capPt]
                eg.1 -= PositionTables.egVal[capPt]
                let lastIdx = 16 + pieceCount.1 - 1
                pieceCount.1 -= 1
                if capturedListIdx >= 16 && capturedListIdx != lastIdx {
                    let movedSq = pieceSq[lastIdx]
                    pieceSq[capturedListIdx] = movedSq
                    sqToListIdx[movedSq] = capturedListIdx
                }
                pieceSq[lastIdx] = -1
            }
            phase -= PositionTables.phaseWeight[capPt]
        }

        let listIdx = sqToListIdx[from]
        sq[to] = moving
        sq[from] = Self.empty
        sqToListIdx[to] = listIdx
        sqToListIdx[from] = -1
        if listIdx >= 0 {
            pieceSq[listIdx] = to
        }

        if moving == 1 { kingSq.0 = to }
        else if moving == 8 { kingSq.1 = to }

        sideToMove = sideToMove == .red ? .black : .red
        return undo
    }

    @inline(__always)
    public mutating func unmakeMove(_ packed: Int32, _ undo: Undo) {
        let m = Int(packed)
        let from = m >> 7
        let to = m & 127
        let moving = sq[to]

        let listIdx = sqToListIdx[to]
        sq[from] = moving
        sqToListIdx[from] = listIdx
        if listIdx >= 0 {
            pieceSq[listIdx] = from
        }

        let captured = undo.captured
        sq[to] = captured
        if captured != Self.empty {
            let capIsRed = captured <= 7
            let capIdx = undo.capturedListIdx
            if capIsRed {
                let lastIdx = pieceCount.0
                pieceCount.0 = lastIdx + 1
                if capIdx >= 0 && capIdx != lastIdx {
                    let displacedSq = pieceSq[capIdx]
                    pieceSq[lastIdx] = displacedSq
                    sqToListIdx[displacedSq] = lastIdx
                }
                if capIdx >= 0 {
                    pieceSq[capIdx] = to
                    sqToListIdx[to] = capIdx
                }
            } else {
                let lastIdx = 16 + pieceCount.1
                pieceCount.1 += 1
                if capIdx >= 16 && capIdx != lastIdx {
                    let displacedSq = pieceSq[capIdx]
                    pieceSq[lastIdx] = displacedSq
                    sqToListIdx[displacedSq] = lastIdx
                }
                if capIdx >= 16 {
                    pieceSq[capIdx] = to
                    sqToListIdx[to] = capIdx
                }
            }
        } else {
            sqToListIdx[to] = -1
        }

        zobrist = undo.prevZobrist
        mg = undo.prevMg
        eg = undo.prevEg
        phase = undo.prevPhase
        kingSq = undo.prevKingSq
        sideToMove = sideToMove == .red ? .black : .red
    }

    @inline(__always)
    public mutating func makeNullMove() -> UInt64 {
        let prev = zobrist
        zobrist ^= PositionTables.zobristSide
        sideToMove = sideToMove == .red ? .black : .red
        return prev
    }

    @inline(__always)
    public mutating func unmakeNullMove(_ prevZobrist: UInt64) {
        zobrist = prevZobrist
        sideToMove = sideToMove == .red ? .black : .red
    }

    public func isKingAttacked(_ side: Side) -> Bool {
        let kSq = side == .red ? kingSq.0 : kingSq.1
        let oppKSq = side == .red ? kingSq.1 : kingSq.0
        if kSq < 0 || oppKSq < 0 { return true }

        let kr = kSq / 9
        let kc = kSq % 9
        let oppKr = oppKSq / 9
        let oppKc = oppKSq % 9

        // 1. Kings facing
        if kc == oppKc {
            let minR = min(kr, oppKr) + 1
            let maxR = max(kr, oppKr)
            var blocked = false
            var r = minR
            while r < maxR {
                if sq[r * 9 + kc] != Self.empty {
                    blocked = true
                    break
                }
                r += 1
            }
            if !blocked { return true }
        }

        let oppOffset: UInt8 = side == .red ? 7 : 0
        let oppRook = oppOffset + 5
        let oppCannon = oppOffset + 6
        let oppHorse = oppOffset + 4
        let oppPawn = oppOffset + 7

        // 2. Orthogonal rays: Rook, Cannon, and Pawn
        let dirs = [(-1, 0), (1, 0), (0, -1), (0, 1)]
        for (dr, dc) in dirs {
            var nr = kr + dr
            var nc = kc + dc
            var jumped = false
            var dist = 0
            while nr >= 0 && nr < 10 && nc >= 0 && nc < 9 {
                dist += 1
                let p = sq[nr * 9 + nc]
                if p != Self.empty {
                    if !jumped {
                        if p == oppRook { return true }
                        if dist == 1 && p == oppPawn {
                            // Enemy pawn attacks sideways or forward toward our palace
                            if dc != 0 || (side == .red && dr == -1) || (side == .black && dr == 1) {
                                return true
                            }
                        }
                        jumped = true
                    } else {
                        if p == oppCannon { return true }
                        break
                    }
                }
                nr += dr
                nc += dc
            }
        }

        // 3. Horse attacks (leg is diagonally adjacent to king)
        let horseJumps = [
            (-2, -1, -1, -1), (-2, 1, -1, 1),
            (2, -1, 1, -1), (2, 1, 1, 1),
            (-1, -2, -1, -1), (1, -2, 1, -1),
            (-1, 2, -1, 1), (1, 2, 1, 1)
        ]
        for (dr, dc, lr, lc) in horseJumps {
            let hr = kr + dr
            let hc = kc + dc
            if hr >= 0 && hr < 10 && hc >= 0 && hc < 9 {
                if sq[hr * 9 + hc] == oppHorse && sq[(kr + lr) * 9 + (kc + lc)] == Self.empty {
                    return true
                }
            }
        }

        return false
    }

    public func generatePseudoMoves(into buffer: inout [Int32], startOffset: Int, capturesOnly: Bool) -> Int {
        var count = 0
        let isRed = sideToMove == .red
        let startIdx = isRed ? 0 : 16
        let endIdx = startIdx + (isRed ? pieceCount.0 : pieceCount.1)
        let minFriendly: UInt8 = isRed ? 1 : 8
        let maxFriendly: UInt8 = isRed ? 7 : 14

        @inline(__always)
        func emit(_ from: Int, _ to: Int) {
            let target = sq[to]
            if target >= minFriendly && target <= maxFriendly { return }
            if capturesOnly && target == Self.empty { return }
            buffer[startOffset + count] = Int32((from << 7) | to)
            count += 1
        }

        for idx in startIdx..<endIdx {
            let from = pieceSq[idx]
            let p = sq[from]
            let pt = isRed ? p : (p - 7)
            let r = from / 9
            let c = from % 9

            switch pt {
            case 1: // King
                let rMin = isRed ? 7 : 0
                let rMax = isRed ? 9 : 2
                if r - 1 >= rMin { emit(from, from - 9) }
                if r + 1 <= rMax { emit(from, from + 9) }
                if c - 1 >= 3 { emit(from, from - 1) }
                if c + 1 <= 5 { emit(from, from + 1) }

            case 2: // Advisor
                let rMin = isRed ? 7 : 0
                let rMax = isRed ? 9 : 2
                if r - 1 >= rMin && c - 1 >= 3 { emit(from, from - 10) }
                if r - 1 >= rMin && c + 1 <= 5 { emit(from, from - 8) }
                if r + 1 <= rMax && c - 1 >= 3 { emit(from, from + 8) }
                if r + 1 <= rMax && c + 1 <= 5 { emit(from, from + 10) }

            case 3: // Elephant
                let rMin = isRed ? 5 : 0
                let rMax = isRed ? 9 : 4
                if r - 2 >= rMin && c - 2 >= 0 && sq[from - 10] == Self.empty { emit(from, from - 20) }
                if r - 2 >= rMin && c + 2 <= 8 && sq[from - 8] == Self.empty { emit(from, from - 16) }
                if r + 2 <= rMax && c - 2 >= 0 && sq[from + 8] == Self.empty { emit(from, from + 16) }
                if r + 2 <= rMax && c + 2 <= 8 && sq[from + 10] == Self.empty { emit(from, from + 20) }

            case 4: // Horse
                if r >= 2 && sq[from - 9] == Self.empty {
                    if c >= 1 { emit(from, from - 19) }
                    if c <= 7 { emit(from, from - 17) }
                }
                if r <= 7 && sq[from + 9] == Self.empty {
                    if c >= 1 { emit(from, from + 17) }
                    if c <= 7 { emit(from, from + 19) }
                }
                if c >= 2 && sq[from - 1] == Self.empty {
                    if r >= 1 { emit(from, from - 11) }
                    if r <= 8 { emit(from, from + 7) }
                }
                if c <= 6 && sq[from + 1] == Self.empty {
                    if r >= 1 { emit(from, from - 7) }
                    if r <= 8 { emit(from, from + 11) }
                }

            case 5: // Rook
                var nr = r - 1
                while nr >= 0 {
                    let to = nr * 9 + c
                    let target = sq[to]
                    if target == Self.empty {
                        if !capturesOnly {
                            buffer[startOffset + count] = Int32((from << 7) | to)
                            count += 1
                        }
                    } else {
                        if target < minFriendly || target > maxFriendly {
                            buffer[startOffset + count] = Int32((from << 7) | to)
                            count += 1
                        }
                        break
                    }
                    nr -= 1
                }
                nr = r + 1
                while nr < 10 {
                    let to = nr * 9 + c
                    let target = sq[to]
                    if target == Self.empty {
                        if !capturesOnly {
                            buffer[startOffset + count] = Int32((from << 7) | to)
                            count += 1
                        }
                    } else {
                        if target < minFriendly || target > maxFriendly {
                            buffer[startOffset + count] = Int32((from << 7) | to)
                            count += 1
                        }
                        break
                    }
                    nr += 1
                }
                var nc = c - 1
                while nc >= 0 {
                    let to = r * 9 + nc
                    let target = sq[to]
                    if target == Self.empty {
                        if !capturesOnly {
                            buffer[startOffset + count] = Int32((from << 7) | to)
                            count += 1
                        }
                    } else {
                        if target < minFriendly || target > maxFriendly {
                            buffer[startOffset + count] = Int32((from << 7) | to)
                            count += 1
                        }
                        break
                    }
                    nc -= 1
                }
                nc = c + 1
                while nc < 9 {
                    let to = r * 9 + nc
                    let target = sq[to]
                    if target == Self.empty {
                        if !capturesOnly {
                            buffer[startOffset + count] = Int32((from << 7) | to)
                            count += 1
                        }
                    } else {
                        if target < minFriendly || target > maxFriendly {
                            buffer[startOffset + count] = Int32((from << 7) | to)
                            count += 1
                        }
                        break
                    }
                    nc += 1
                }

            case 6: // Cannon
                var nr = r - 1
                var jumped = false
                while nr >= 0 {
                    let to = nr * 9 + c
                    let target = sq[to]
                    if !jumped {
                        if target == Self.empty {
                            if !capturesOnly {
                                buffer[startOffset + count] = Int32((from << 7) | to)
                                count += 1
                            }
                        } else {
                            jumped = true
                        }
                    } else if target != Self.empty {
                        if target < minFriendly || target > maxFriendly {
                            buffer[startOffset + count] = Int32((from << 7) | to)
                            count += 1
                        }
                        break
                    }
                    nr -= 1
                }
                nr = r + 1
                jumped = false
                while nr < 10 {
                    let to = nr * 9 + c
                    let target = sq[to]
                    if !jumped {
                        if target == Self.empty {
                            if !capturesOnly {
                                buffer[startOffset + count] = Int32((from << 7) | to)
                                count += 1
                            }
                        } else {
                            jumped = true
                        }
                    } else if target != Self.empty {
                        if target < minFriendly || target > maxFriendly {
                            buffer[startOffset + count] = Int32((from << 7) | to)
                            count += 1
                        }
                        break
                    }
                    nr += 1
                }
                var nc = c - 1
                jumped = false
                while nc >= 0 {
                    let to = r * 9 + nc
                    let target = sq[to]
                    if !jumped {
                        if target == Self.empty {
                            if !capturesOnly {
                                buffer[startOffset + count] = Int32((from << 7) | to)
                                count += 1
                            }
                        } else {
                            jumped = true
                        }
                    } else if target != Self.empty {
                        if target < minFriendly || target > maxFriendly {
                            buffer[startOffset + count] = Int32((from << 7) | to)
                            count += 1
                        }
                        break
                    }
                    nc -= 1
                }
                nc = c + 1
                jumped = false
                while nc < 9 {
                    let to = r * 9 + nc
                    let target = sq[to]
                    if !jumped {
                        if target == Self.empty {
                            if !capturesOnly {
                                buffer[startOffset + count] = Int32((from << 7) | to)
                                count += 1
                            }
                        } else {
                            jumped = true
                        }
                    } else if target != Self.empty {
                        if target < minFriendly || target > maxFriendly {
                            buffer[startOffset + count] = Int32((from << 7) | to)
                            count += 1
                        }
                        break
                    }
                    nc += 1
                }

            case 7: // Pawn
                if isRed {
                    if r > 0 { emit(from, from - 9) }
                    if r <= 4 {
                        if c > 0 { emit(from, from - 1) }
                        if c < 8 { emit(from, from + 1) }
                    }
                } else {
                    if r < 9 { emit(from, from + 9) }
                    if r >= 5 {
                        if c > 0 { emit(from, from - 1) }
                        if c < 8 { emit(from, from + 1) }
                    }
                }

            default:
                break
            }
        }
        return count
    }

    public func perft(depth: Int) -> UInt64 {
        if depth <= 0 { return 1 }
        var pos = self
        var buf = [Int32](repeating: 0, count: 128)
        return pos.perftRec(depth: depth, buffer: &buf, ply: 0)
    }

    private mutating func perftRec(depth: Int, buffer: inout [Int32], ply: Int) -> UInt64 {
        let offset = ply * 128
        if buffer.count < offset + 128 {
            buffer.append(contentsOf: repeatElement(0, count: 128))
        }
        let count = generatePseudoMoves(into: &buffer, startOffset: offset, capturesOnly: false)
        var nodes: UInt64 = 0
        let mover = sideToMove
        for i in 0..<count {
            let m = buffer[offset + i]
            let undo = makeMove(m)
            if !isKingAttacked(mover) {
                if depth == 1 {
                    nodes += 1
                } else {
                    nodes += perftRec(depth: depth - 1, buffer: &buffer, ply: ply + 1)
                }
            }
            unmakeMove(m, undo)
        }
        return nodes
    }
}
