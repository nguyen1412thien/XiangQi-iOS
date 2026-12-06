import Foundation

extension XiangqiEngine {
    public enum RepetitionOutcome: Sendable {
        case perpetualOffender(Side)
        case draw
    }

    public static func repetitionOutcome(history: [MoveRecord]) -> RepetitionOutcome? {
        guard history.count >= 4, let initialBoard = history.first?.boardBefore else { return nil }

        func key(_ board: [[Piece?]], turn: Side) -> String {
            turn.rawValue + "|" + board.map { row in
                row.map { $0?.code ?? "." }.joined()
            }.joined(separator: "/")
        }

        var nextIdentity = 0
        var identities: [[String?]] = initialBoard.map { row in
            row.map { piece in
                guard piece != nil else { return nil }
                defer { nextIdentity += 1 }
                return "p\(nextIdentity)"
            }
        }
        var identityBoards = [identities]
        var positionKeys = [key(initialBoard, turn: .red)]

        for record in history {
            let nextBoard = applyMove(record.boardBefore, move: record.move)
            positionKeys.append(key(nextBoard, turn: record.side.opposite))
            var nextIdentities = identities
            nextIdentities[record.move.toR][record.move.toC] = nextIdentities[record.move.fromR][record.move.fromC]
            nextIdentities[record.move.fromR][record.move.fromC] = nil
            identities = nextIdentities
            identityBoards.append(identities)
        }

        let currentKey = positionKeys[positionKeys.count - 1]
        let occurrences = positionKeys.indices.filter { positionKeys[$0] == currentKey }
        guard occurrences.count >= 3 else { return nil }
        let cycleStart = occurrences[occurrences.count - 3]
        let cycleEnd = occurrences[occurrences.count - 1]
        var offenders: [Side] = []

        for side in [Side.red, .black] {
            var moves: [(isCheck: Bool, targets: Set<String>)] = []
            for index in cycleStart..<cycleEnd where history[index].side == side {
                let record = history[index]
                let nextBoard = applyMove(record.boardBefore, move: record.move)
                var targets = Set<String>()
                for candidate in getLegalMoves(nextBoard, side: side) {
                    guard let target = nextBoard[candidate.toR][candidate.toC],
                          target.side != side,
                          let identity = identityBoards[index + 1][candidate.toR][candidate.toC] else {
                        continue
                    }
                    targets.insert(identity)
                }
                moves.append((record.isCheck, targets))
            }

            guard !moves.isEmpty else { continue }
            if moves.allSatisfy(\.isCheck) {
                offenders.append(side)
                continue
            }
            let commonTargets = moves.dropFirst().reduce(moves[0].targets) { $0.intersection($1.targets) }
            if !commonTargets.isEmpty { offenders.append(side) }
        }

        if offenders.count == 1, let offender = offenders.first {
            return .perpetualOffender(offender)
        }
        return .draw
    }
}
