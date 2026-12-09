import Foundation
import XiangqiCore
import XiangqiEngine

func parseIntArg(_ args: [String], flag: String, defaultValue: Int) -> Int {
    guard let idx = args.firstIndex(of: flag), idx + 1 < args.count, let v = Int(args[idx + 1]) else {
        return defaultValue
    }
    return v
}

func parseStringArg(_ args: [String], flag: String, defaultValue: String) -> String {
    guard let idx = args.firstIndex(of: flag), idx + 1 < args.count else {
        return defaultValue
    }
    return args[idx + 1]
}

func moveToUCI(_ m: Move) -> String {
    let files = Array("abcdefghi")
    let fc = files[m.fromC]
    let fr = 9 - m.fromR
    let tc = files[m.toC]
    let tr = 9 - m.toR
    return "\(fc)\(fr)\(tc)\(tr)"
}

func uciToMove(_ s: String) -> Move? {
    let chars = Array(s.lowercased())
    guard chars.count == 4,
          let fc = chars[0].asciiValue, fc >= 97, fc <= 105,
          let fr = Int(String(chars[1])), fr >= 0, fr <= 9,
          let tc = chars[2].asciiValue, tc >= 97, tc <= 105,
          let tr = Int(String(chars[3])), tr >= 0, tr <= 9 else {
        return nil
    }
    return Move(fromR: 9 - fr, fromC: Int(fc - 97), toR: 9 - tr, toC: Int(tc - 97))
}

func runPerft(args: [String]) {
    let depth = parseIntArg(args, flag: "--depth", defaultValue: 3)
    let pos = Position(board: XiangqiEngine.createInitialBoard(), sideToMove: .red)
    let start = DispatchTime.now().uptimeNanoseconds
    let nodes = pos.perft(depth: depth)
    let elapsedMs = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000.0
    print("perft(\(depth)) = \(nodes) nodes in \(String(format: "%.2f", elapsedMs)) ms")
}

func runBench(args: [String]) {
    let timeMs = parseIntArg(args, flag: "--time", defaultValue: 1500)
    let fens = [
        "rnbakabnr/9/1c5c1/p1p1p1p1p/9/9/P1P1P1P1P/1C5C1/9/RNBAKABNR w - - 0 1",
        "r1bakab1r/9/1cn4c1/p1p1p1p1p/9/2P6/P3P1P1P/1C2C1N2/9/RNBAKAB1R w - - 0 1",
        "r2akab2/9/1cn1b2c1/p1p1p3p/6p2/2P6/P3P1P1P/1CN1C1N2/9/R1BAKAB1R w - - 0 1",
        "4ka3/4a4/9/4R4/9/9/9/9/4A4/4K4 w - - 0 1",
        "3ak4/9/4b4/9/4R4/2N6/9/9/4A4/4K4 w - - 0 1",
        "2bak4/4a4/4b4/p3R3p/9/9/P3P3P/1C2C4/4A4/4KAB2 b - - 0 1",
        "r1bakabr1/9/1c4nc1/p1p1p1p1p/9/9/P1P1P1P1P/1C2C1N2/9/RNBAKAB1R b - - 0 1",
        "3k5/4a4/9/9/4C4/4C4/9/9/4A4/4K4 w - - 0 1"
    ]

    let engine = XiangqiSearchEngine(ttMegabytes: 16)
    var totalNodes: UInt64 = 0
    var totalTimeMs = 0

    for (idx, fen) in fens.enumerated() {
        guard let pos = try? Position(fen: fen) else { continue }
        engine.newGame()
        let info = engine.search(pos, historyHashes: [], limits: SearchLimits(depth: 16, moveTimeMs: timeMs, multiPV: 1, threads: 1))
        if let info {
            totalNodes += info.nodes
            totalTimeMs += info.timeMs
            let bestStr = info.lines.first.map { moveToUCI($0.move) } ?? "-"
            print("[\(idx + 1)/\(fens.count)] depth=\(info.depth) nodes=\(info.nodes) nps=\(info.nps) time=\(info.timeMs)ms best=\(bestStr)")
        }
    }
    let avgNps = totalTimeMs > 0 ? Int(totalNodes * 1000 / UInt64(totalTimeMs)) : 0
    print("BENCH TOTAL: nodes=\(totalNodes) time=\(totalTimeMs)ms nps=\(avgNps)")
}

func runUCI() {
    let engine = XiangqiSearchEngine(ttMegabytes: 32)
    var pos = Position(board: XiangqiEngine.createInitialBoard(), sideToMove: .red)
    var historyHashes: [UInt64] = []

    while let line = readLine() {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { continue }
        let parts = trimmed.split(separator: " ").map(String.init)
        guard let cmd = parts.first else { continue }

        switch cmd {
        case "uci", "ucci":
            print("id name XiangqiKit")
            print("id author XiangqiKit")
            print("uciok")
        case "isready":
            print("readyok")
        case "ucinewgame":
            engine.newGame()
        case "position":
            var idx = 1
            if idx < parts.count && parts[idx] == "startpos" {
                pos = Position(board: XiangqiEngine.createInitialBoard(), sideToMove: .red)
                idx += 1
            } else if idx < parts.count && parts[idx] == "fen" {
                idx += 1
                var fenParts: [String] = []
                while idx < parts.count && parts[idx] != "moves" {
                    fenParts.append(parts[idx])
                    idx += 1
                }
                if let p = try? Position(fen: fenParts.joined(separator: " ")) {
                    pos = p
                }
            }
            historyHashes = [pos.zobrist]
            if idx < parts.count && parts[idx] == "moves" {
                idx += 1
                while idx < parts.count {
                    if let m = uciToMove(parts[idx]) {
                        _ = pos.makeMove(Position.packMove(m))
                        historyHashes.append(pos.zobrist)
                    }
                    idx += 1
                }
            }
        case "go":
            var depth = 16
            var nodes: UInt64?
            var movetime: Int?
            var idx = 1
            while idx < parts.count {
                if parts[idx] == "depth", idx + 1 < parts.count, let v = Int(parts[idx + 1]) {
                    depth = v; idx += 2
                } else if parts[idx] == "nodes", idx + 1 < parts.count, let v = UInt64(parts[idx + 1]) {
                    nodes = v; idx += 2
                } else if parts[idx] == "movetime", idx + 1 < parts.count, let v = Int(parts[idx + 1]) {
                    movetime = v; idx += 2
                } else {
                    idx += 1
                }
            }
            if movetime == nil && nodes == nil && depth == 16 {
                movetime = 2000
            }
            let limits = SearchLimits(depth: depth, nodes: nodes, moveTimeMs: movetime, multiPV: 1, threads: 1)
            if let info = engine.search(pos, historyHashes: historyHashes, limits: limits), let best = info.lines.first {
                let pvStr = best.pv.map(moveToUCI).joined(separator: " ")
                let scoreStr: String
                switch best.score {
                case .cp(let cp): scoreStr = "cp \(cp)"
                case .mate(let plies): scoreStr = "mate \(plies >= 0 ? (plies + 1) / 2 : -((abs(plies) + 1) / 2))"
                }
                print("info depth \(info.depth) score \(scoreStr) nodes \(info.nodes) nps \(info.nps) time \(info.timeMs) pv \(pvStr)")
                print("bestmove \(moveToUCI(best.move))")
            } else {
                print("bestmove 0000")
            }
        case "stop":
            engine.stop()
        case "quit":
            return
        default:
            break
        }
        fflush(stdout)
    }
}

func randomOpeningPosition(plies: Int) -> (Position, [UInt64]) {
    var pos = Position(board: XiangqiEngine.createInitialBoard(), sideToMove: .red)
    var hashes: [UInt64] = [pos.zobrist]
    var buf = [Int32](repeating: 0, count: 128)
    for _ in 0..<plies {
        let count = pos.generatePseudoMoves(into: &buf, startOffset: 0, capturesOnly: false)
        var legal: [Int32] = []
        let mover = pos.sideToMove
        for i in 0..<count {
            let m = buf[i]
            let u = pos.makeMove(m)
            if !pos.isKingAttacked(mover) { legal.append(m) }
            pos.unmakeMove(m, u)
        }
        guard let pick = legal.randomElement() else { break }
        _ = pos.makeMove(pick)
        hashes.append(pos.zobrist)
    }
    return (pos, hashes)
}

func runSelfplay(args: [String]) {
    let games = parseIntArg(args, flag: "--games", defaultValue: 10)
    let nodes = UInt64(parseIntArg(args, flag: "--nodes", defaultValue: 15_000))
    let threads = parseIntArg(args, flag: "--threads", defaultValue: 1)

    let engineA = XiangqiSearchEngine(ttMegabytes: 16)
    let engineB = XiangqiSearchEngine(ttMegabytes: 16)
    var wins = 0, draws = 0, losses = 0

    for g in 0..<games {
        var (pos, hashes) = randomOpeningPosition(plies: 4)
        engineA.newGame()
        engineB.newGame()
        let aIsRed = (g % 2 == 0)
        var outcome: Int? = nil

        for _ in 0..<180 {
            let isA = (pos.sideToMove == .red) == aIsRed
            let eng = isA ? engineA : engineB
            guard let info = eng.search(pos, historyHashes: hashes, limits: SearchLimits(depth: 12, nodes: nodes, threads: threads)),
                  let best = info.lines.first else {
                // Current side has no legal moves -> loses
                outcome = (pos.sideToMove == .red) ? (aIsRed ? -1 : 1) : (aIsRed ? 1 : -1)
                break
            }
            _ = pos.makeMove(best.move.fromR * 9 + best.move.fromC >= 0 ? Position.packMove(best.move) : 0)
            hashes.append(pos.zobrist)
            if hashes.filter({ $0 == pos.zobrist }).count >= 3 {
                outcome = 0
                break
            }
        }
        let res = outcome ?? 0
        if res > 0 { wins += 1 } else if res < 0 { losses += 1 } else { draws += 1 }
    }
    let score = (Double(wins) + 0.5 * Double(draws)) / Double(max(1, games))
    let clamped = min(0.999, max(0.001, score))
    let elo = -400.0 * log10(1.0 / clamped - 1.0)
    print("Selfplay (\(games) games, \(nodes) nodes): W=\(wins) D=\(draws) L=\(losses) | Elo diff = \(String(format: "%+.1f", elo))")
}

func runDatagen(args: [String]) {
    let games = parseIntArg(args, flag: "--games", defaultValue: 50)
    let depth = parseIntArg(args, flag: "--depth", defaultValue: 6)
    let threads = max(1, parseIntArg(args, flag: "--threads", defaultValue: ProcessInfo.processInfo.activeProcessorCount))
    let outPath = parseStringArg(args, flag: "--out", defaultValue: "nnue_data.bin")

    final class DataBuffer: @unchecked Sendable {
        private let lock = NSLock()
        var data = Data()
        func append(_ chunk: Data) {
            lock.lock()
            data.append(chunk)
            lock.unlock()
        }
    }
    let buffer = DataBuffer()
    let group = DispatchGroup()
    let gamesPerThread = max(1, (games + threads - 1) / threads)

    for tid in 0..<threads {
        let startG = tid * gamesPerThread
        let endG = min(games, startG + gamesPerThread)
        if startG >= endG { continue }
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            let engine = XiangqiSearchEngine(ttMegabytes: 16)
            var localData = Data()
            for _ in startG..<endG {
                var (pos, hashes) = randomOpeningPosition(plies: 6)
                engine.newGame()
                var samples: [(sq: [UInt8], side: UInt8, score: Int16)] = []
                var outcome: Int8 = 0

                for _ in 0..<180 {
                    guard let info = engine.search(pos, historyHashes: hashes, limits: SearchLimits(depth: depth, moveTimeMs: 400)),
                          let best = info.lines.first else {
                        outcome = pos.sideToMove == .red ? -1 : 1
                        break
                    }
                    let isCap = pos.sq[best.move.toR * 9 + best.move.toC] != 0
                    if !pos.isKingAttacked(pos.sideToMove) && !isCap {
                        let cp = max(-30_000, min(30_000, best.score.rawCP))
                        let redCp = pos.sideToMove == .red ? cp : -cp
                        samples.append((pos.sq, pos.sideToMove == .red ? 0 : 1, Int16(redCp)))
                    }
                    _ = pos.makeMove(Position.packMove(best.move))
                    hashes.append(pos.zobrist)
                    if hashes.filter({ $0 == pos.zobrist }).count >= 3 {
                        outcome = 0
                        break
                    }
                }

                for s in samples {
                    localData.append(contentsOf: s.sq)
                    localData.append(s.side)
                    var sc = s.score.littleEndian
                    withUnsafeBytes(of: &sc) { localData.append(contentsOf: $0) }
                    localData.append(UInt8(bitPattern: outcome))
                }
            }
            buffer.append(localData)
            group.leave()
        }
    }
    group.wait()

    let allRecords = buffer.data

    let url = URL(fileURLWithPath: outPath)
    try? allRecords.write(to: url)
    let count = allRecords.count / 94
    print("Datagen complete: \(count) positions written to \(outPath) (\(allRecords.count) bytes)")
}

let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "perft":
    runPerft(args: Array(args.dropFirst()))
case "bench":
    runBench(args: Array(args.dropFirst()))
case "uci":
    runUCI()
case "selfplay":
    runSelfplay(args: Array(args.dropFirst()))
case "datagen":
    runDatagen(args: Array(args.dropFirst()))
default:
    print("Usage: xqtool <perft|bench|uci|selfplay|datagen> [options]")
}
