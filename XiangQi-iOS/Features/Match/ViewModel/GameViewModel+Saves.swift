import Foundation
import SwiftUI
import Observation

extension GameViewModel {
    // MARK: - Saves
    var savesFileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("xiangqi_saves.json")
    }

    func loadSavedGames() {
        guard let data = try? Data(contentsOf: savesFileURL),
              let decoded = try? JSONDecoder().decode([SavedGame].self, from: data) else {
            savedGames = []
            return
        }
        savedGames = decoded.sorted { $0.date > $1.date }
    }

    func saveCurrentGame(name: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM HH:mm"
        let finalName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Ván \(formatter.string(from: Date()))"
            : name.trimmingCharacters(in: .whitespacesAndNewlines)

        let save = SavedGame(
            id: UUID(),
            name: finalName,
            date: Date(),
            mode: mode == .pvp ? .local : mode,
            aiLevel: aiLevel,
            playerSide: playerSide,
            turn: turn,
            board: board,
            history: history
        )
        savedGames.insert(save, at: 0)
        persistSaves()
    }

    func loadGame(_ save: SavedGame) {
        cancelCoachPrecompute()
        pendingMoveAudio = nil
        pendingMoveAudioRecords.removeAll()
        pendingReplayForwardAudio = nil
        pendingReplayBackwardAudio = nil
        pendingUndoAudio = nil
        winStreakBeforeGameOver = nil
        aiTask?.cancel()
        aiTask = nil
        aiRequestID = nil
        stopAutoReplay()
        if mode == .pvp {
            leavePvpRoom()
        }
        gameSession = UUID()
        isCoachTyping = false
        coachHighlightMove = nil
        mode = save.mode
        aiLevel = save.aiLevel
        playerSide = save.playerSide
        isLocalBoardFlipped = false
        hasStartedMatch = true
        turn = save.turn
        board = save.board
        history = save.history.map { item in
            MoveRecord(
                id: item.id,
                move: item.move,
                side: item.side,
                notation: XiangqiEngine.toNotation(boardBefore: item.boardBefore, move: item.move),
                captured: item.captured,
                boardBefore: item.boardBefore,
                boardAfter: item.boardAfter,
                isCheck: item.isCheck
            )
        }
        lastMove = save.history.last?.move
        inCheckSide = XiangqiEngine.isInCheck(board, side: turn) ? turn : nil
        gameOver = XiangqiEngine.getLegalMoves(board, side: turn).isEmpty
        winner = gameOver ? turn.opposite : nil
        gameOverReason = gameOver ? (inCheckSide == nil ? "Hết nước đi" : "Chiếu bí") : ""
        if !gameOver, let repetition = XiangqiEngine.repetitionOutcome(history: history) {
            switch repetition {
            case .perpetualOffender(let offender):
                finishGame(winner: offender.opposite, reason: "Lặp chiếu/đuổi liên tục")
            case .draw:
                finishGame(winner: nil, reason: "Hòa do lặp thế cờ")
            }
        }
        replayIndex = nil
        selectedSquare = nil
        legalMovesForSelected = []
        coachHighlightMove = nil
        isAIThinking = false

        if mode == .ai && !gameOver && turn != playerSide {
            triggerAIMove()
        } else {
            precomputeCoachSuggestion()
        }
    }

    func deleteSave(_ save: SavedGame) {
        savedGames.removeAll { $0.id == save.id }
        persistSaves()
    }

    func persistSaves() {
        if let data = try? JSONEncoder().encode(savedGames) {
            try? data.write(to: savesFileURL)
        }
    }
}
