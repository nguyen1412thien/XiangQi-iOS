import XCTest
@testable import XiangqiCore
@testable import XiangqiEngine

final class PerftAndEngineTests: XCTestCase {
    func testInitialPerft() {
        let pos = Position(board: XiangqiEngine.createInitialBoard(), sideToMove: .red)
        XCTAssertEqual(pos.perft(depth: 1), 44)
        XCTAssertEqual(pos.perft(depth: 2), 1920)
        XCTAssertEqual(pos.perft(depth: 3), 79666)
    }

    func testRulesKingsFacingAndBlocks() throws {
        // Kings facing directly
        let facingPos = try Position(fen: "4k4/9/9/9/9/9/9/9/9/4K4 w - - 0 1")
        XCTAssertTrue(facingPos.isKingAttacked(.red))
        XCTAssertTrue(facingPos.isKingAttacked(.black))

        // Horse leg blocked
        let horsePos = try Position(fen: "4k4/9/9/9/9/9/9/4P4/4N4/4K4 w - - 0 1")
        let horseMoves = XiangqiEngine.getLegalMovesForSquare(horsePos.toBoard(), r: 8, c: 4)
        // Blocked upward by pawn at (7,4), so (6,3) and (6,5) must NOT be legal
        XCTAssertFalse(horseMoves.contains(Move(fromR: 8, fromC: 4, toR: 6, toC: 3)))
        XCTAssertFalse(horseMoves.contains(Move(fromR: 8, fromC: 4, toR: 6, toC: 5)))

        // Elephant eye blocked
        let elePos = try Position(fen: "4k4/9/9/9/9/9/9/9/3P5/2B1K4 w - - 0 1")
        let eleMoves = XiangqiEngine.getLegalMovesForSquare(elePos.toBoard(), r: 9, c: 2)
        XCTAssertFalse(eleMoves.contains(Move(fromR: 9, fromC: 2, toR: 7, toC: 4)))

        // Cannon screen capture
        let cannonPos = try Position(fen: "4k4/9/9/4p4/9/4C4/9/9/9/4K4 w - - 0 1")
        let cannonMoves = XiangqiEngine.getLegalMovesForSquare(cannonPos.toBoard(), r: 5, c: 4)
        // Can capture black king at (0,4) jumping over pawn at (3,4)
        XCTAssertTrue(cannonMoves.contains(Move(fromR: 5, fromC: 4, toR: 0, toC: 4)))
    }

    func testSearchFindsMateAndNNUEFallback() throws {
        // Double-rook ladder mate-in-1: R(9,1)->(0,1) while R(1,0) cuts off rank 1
        let mateFen = "4k4/R8/9/9/9/9/9/9/9/1R1K5 w - - 0 1"
        let pos = try Position(fen: mateFen)
        let engine = XiangqiSearchEngine(ttMegabytes: 4)
        let info = engine.search(pos, historyHashes: [], limits: SearchLimits(depth: 4, moveTimeMs: 1000))
        XCTAssertNotNil(info?.lines.first)
        XCTAssertTrue(info?.lines.first?.score.isMate == true)

        // NNUE fallback returns classical eval cleanly when no xiangqi.nnue exists
        let nnue = NNUEEvaluator(url: nil)
        let classical = ClassicalEvaluator()
        let startPos = Position(board: XiangqiEngine.createInitialBoard(), sideToMove: .red)
        XCTAssertEqual(nnue.evaluate(startPos), classical.evaluate(startPos))
    }

    func testIncrementalNNUEMatchesFullEvaluation() throws {
        guard let nnue = NNUEEvaluator.loadBundled() else {
            return
        }
        var pos = Position(board: XiangqiEngine.createInitialBoard(), sideToMove: .red)
        let stack = NNUEEvaluator.AccumulatorStack(capacity: 256)
        nnue.refreshAccumulator(stack, ply: 0, pos: pos)
        XCTAssertEqual(nnue.evaluate(sideToMove: pos.sideToMove, stack: stack, ply: 0), nnue.evaluate(pos))

        var buf = [Int32](repeating: 0, count: 128)
        var ply = 0
        var history: [(Int32, Position.Undo)] = []

        // Play 120 deterministic pseudo-random legal moves and verify 0 diff at every ply
        for step in 0..<120 {
            let count = pos.generatePseudoMoves(into: &buf, startOffset: 0, capturesOnly: false)
            var legal: [Int32] = []
            let mover = pos.sideToMove
            for i in 0..<count {
                let m = buf[i]
                let u = pos.makeMove(m)
                if !pos.isKingAttacked(mover) { legal.append(m) }
                pos.unmakeMove(m, u)
            }
            guard !legal.isEmpty else { break }

            let move = legal[(step * 37 + 13) % legal.count]
            let fromSq = Int(move >> 7)
            let toSq = Int(move & 127)
            let movedCode = Int(pos.sq[fromSq])
            let capturedCode = Int(pos.sq[toSq])

            let undo = pos.makeMove(move)
            nnue.pushMove(
                stack,
                from: ply,
                to: ply + 1,
                posAfterMove: pos,
                fromSq: fromSq,
                toSq: toSq,
                movedCode: movedCode,
                capturedCode: capturedCode
            )
            ply += 1
            history.append((move, undo))

            let incScore = nnue.evaluate(sideToMove: pos.sideToMove, stack: stack, ply: ply)
            let fullScore = nnue.evaluate(pos)
            XCTAssertEqual(incScore, fullScore, "Mismatch at ply \(ply)")
        }

        // Unwind all moves and verify parent plies remained intact
        while let (move, undo) = history.popLast() {
            pos.unmakeMove(move, undo)
            ply -= 1
            let incScore = nnue.evaluate(sideToMove: pos.sideToMove, stack: stack, ply: ply)
            let fullScore = nnue.evaluate(pos)
            XCTAssertEqual(incScore, fullScore, "Mismatch after unmake at ply \(ply)")
        }
    }
}
