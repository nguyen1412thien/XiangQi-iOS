import Foundation
import SwiftUI
import Observation

extension GameViewModel {
    // MARK: - Storage Paths
    private var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var savesDirectoryURL: URL {
        documentsDirectory.appendingPathComponent("XiangQiSaves", isDirectory: true)
    }

    var gameDetailsDirectoryURL: URL {
        savesDirectoryURL.appendingPathComponent("games", isDirectory: true)
    }

    var savesIndexURL: URL {
        savesDirectoryURL.appendingPathComponent("saves_index.json")
    }

    var autoSaveURL: URL {
        savesDirectoryURL.appendingPathComponent("autosave.json")
    }

    var legacySavesFileURL: URL {
        documentsDirectory.appendingPathComponent("xiangqi_saves.json")
    }

    private func gameDetailURL(for id: UUID) -> URL {
        gameDetailsDirectoryURL.appendingPathComponent("\(id.uuidString).json")
    }

    private func ensureSavesDirectory() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: gameDetailsDirectoryURL.path) {
            try? fm.createDirectory(at: gameDetailsDirectoryURL, withIntermediateDirectories: true)
        }
    }

    // MARK: - Load & Migration
    func loadSavedGames() {
        ensureSavesDirectory()
        migrateLegacySavesIfNeeded()

        if let data = try? Data(contentsOf: savesIndexURL),
           let decoded = try? JSONDecoder().decode([SavedGameSummary].self, from: data) {
            savedGames = decoded.sorted { $0.updatedAt > $1.updatedAt }
        } else {
            savedGames = []
        }

        if let autoData = try? Data(contentsOf: autoSaveURL),
           let decodedAuto = try? JSONDecoder().decode(AutoSaveSnapshot.self, from: autoData) {
            autoSaveSnapshot = decodedAuto
        } else {
            autoSaveSnapshot = nil
        }
    }

    private func migrateLegacySavesIfNeeded() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: legacySavesFileURL.path),
              !fm.fileExists(atPath: savesIndexURL.path),
              let data = try? Data(contentsOf: legacySavesFileURL),
              let legacyList = try? JSONDecoder().decode([LegacySavedGame].self, from: data) else {
            return
        }

        var migratedSummaries: [SavedGameSummary] = []
        for legacy in legacyList {
            let initialBoard = legacy.history.first?.boardBefore ?? legacy.board
            let initialTurn = legacy.history.first?.side ?? legacy.turn
            let initialFEN = XiangqiEngine.toFEN(initialBoard, turn: initialTurn)
            let lastFEN = XiangqiEngine.toFEN(legacy.board, turn: legacy.turn)
            let moves = legacy.history.map(\.move)

            let summary = SavedGameSummary(
                id: legacy.id,
                name: legacy.name,
                date: legacy.date,
                updatedAt: legacy.date,
                mode: legacy.mode,
                aiLevel: legacy.aiLevel,
                playerSide: legacy.playerSide,
                turn: legacy.turn,
                moveCount: moves.count,
                lastFEN: lastFEN,
                isFinished: false
            )
            let detail = SavedGameDetail(
                id: legacy.id,
                initialFEN: initialFEN,
                moves: moves
            )
            writeJSON(detail, to: gameDetailURL(for: legacy.id))
            migratedSummaries.append(summary)
        }

        migratedSummaries.sort { $0.updatedAt > $1.updatedAt }
        writeJSON(migratedSummaries, to: savesIndexURL)

        let backupURL = documentsDirectory.appendingPathComponent("xiangqi_saves.json.migrated")
        try? fm.moveItem(at: legacySavesFileURL, to: backupURL)
    }

    // MARK: - Save, Update, Rename & Delete
    func saveCurrentGame(name: String, overwriteExisting: Bool = false) {
        ensureSavesDirectory()
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM HH:mm"
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)

        let initialBoard = history.first?.boardBefore ?? board
        let initialTurn = history.first?.side ?? turn
        let initialFEN = XiangqiEngine.toFEN(initialBoard, turn: initialTurn)
        let lastFEN = XiangqiEngine.toFEN(board, turn: turn)
        let moves = history.map(\.move)
        let effectiveMode: GameMode = mode == .pvp ? .local : mode
        let now = Date()

        if overwriteExisting, let existingID = currentSaveID,
           let idx = savedGames.firstIndex(where: { $0.id == existingID && !$0.isFinished }) {
            let existing = savedGames[idx]
            let finalName = trimmed.isEmpty ? existing.name : trimmed
            let updated = SavedGameSummary(
                id: existing.id,
                name: finalName,
                date: existing.date,
                updatedAt: now,
                mode: effectiveMode,
                aiLevel: aiLevel,
                playerSide: playerSide,
                turn: turn,
                moveCount: moves.count,
                lastFEN: lastFEN,
                isFinished: gameOver,
                winner: winner,
                gameOverReason: gameOverReason
            )
            let detail = SavedGameDetail(id: existing.id, initialFEN: initialFEN, moves: moves)
            writeJSON(detail, to: gameDetailURL(for: existing.id))
            savedGames.remove(at: idx)
            savedGames.insert(updated, at: 0)
            persistSavesIndex()
            return
        }

        let newID = UUID()
        let finalName = trimmed.isEmpty ? "Ván \(formatter.string(from: now))" : trimmed
        let summary = SavedGameSummary(
            id: newID,
            name: finalName,
            date: now,
            updatedAt: now,
            mode: effectiveMode,
            aiLevel: aiLevel,
            playerSide: playerSide,
            turn: turn,
            moveCount: moves.count,
            lastFEN: lastFEN,
            isFinished: gameOver,
            winner: winner,
            gameOverReason: gameOverReason
        )
        let detail = SavedGameDetail(id: newID, initialFEN: initialFEN, moves: moves)
        writeJSON(detail, to: gameDetailURL(for: newID))
        savedGames.insert(summary, at: 0)
        if !gameOver {
            currentSaveID = newID
        }
        persistSavesIndex()
    }

    func recordFinishedMatchToHistory() {
        guard !hasRecordedCurrentFinishedMatch, gameOver, !history.isEmpty else { return }
        hasRecordedCurrentFinishedMatch = true
        ensureSavesDirectory()

        let initialBoard = history.first?.boardBefore ?? board
        let initialTurn = history.first?.side ?? .red
        let initialFEN = XiangqiEngine.toFEN(initialBoard, turn: initialTurn)
        let lastFEN = XiangqiEngine.toFEN(board, turn: turn)
        let moves = history.map(\.move)
        let effectiveMode: GameMode = mode == .pvp ? .local : mode
        let now = Date()

        let resultTitle: String
        if let winner {
            if mode == .ai {
                resultTitle = winner == playerSide ? "Thắng Máy (Cấp \(aiLevel))" : "Thua Máy (Cấp \(aiLevel))"
            } else {
                resultTitle = "\(winner.displayName) thắng"
            }
        } else {
            resultTitle = "Hòa cờ"
        }

        let id = UUID()
        let summary = SavedGameSummary(
            id: id,
            name: resultTitle,
            date: now,
            updatedAt: now,
            mode: effectiveMode,
            aiLevel: aiLevel,
            playerSide: playerSide,
            turn: turn,
            moveCount: moves.count,
            lastFEN: lastFEN,
            isFinished: true,
            winner: winner,
            gameOverReason: gameOverReason
        )
        let detail = SavedGameDetail(id: id, initialFEN: initialFEN, moves: moves)
        writeJSON(detail, to: gameDetailURL(for: id))
        savedGames.insert(summary, at: 0)
        persistSavesIndex()
    }

    func renameSave(_ save: SavedGameSummary, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = savedGames.firstIndex(where: { $0.id == save.id }) else { return }
        savedGames[idx].name = trimmed
        savedGames[idx].updatedAt = Date()
        savedGames.sort { $0.updatedAt > $1.updatedAt }
        persistSavesIndex()
    }

    func deleteSave(_ save: SavedGameSummary) {
        savedGames.removeAll { $0.id == save.id }
        if currentSaveID == save.id {
            currentSaveID = nil
        }
        try? FileManager.default.removeItem(at: gameDetailURL(for: save.id))
        persistSavesIndex()
    }

    func persistSavesIndex() {
        writeJSON(savedGames, to: savesIndexURL)
    }

    // MARK: - Auto-Save
    func autoSaveCurrentMatch() {
        guard hasStartedMatch, mode != .pvp, !gameOver, !history.isEmpty else { return }
        ensureSavesDirectory()

        let initialBoard = history.first?.boardBefore ?? board
        let initialTurn = history.first?.side ?? .red
        let snapshot = AutoSaveSnapshot(
            mode: mode,
            aiLevel: aiLevel,
            playerSide: playerSide,
            turn: turn,
            initialFEN: XiangqiEngine.toFEN(initialBoard, turn: initialTurn),
            moves: history.map(\.move),
            lastFEN: XiangqiEngine.toFEN(board, turn: turn),
            currentSaveID: currentSaveID
        )
        autoSaveSnapshot = snapshot
        writeJSON(snapshot, to: autoSaveURL)
    }

    func clearAutoSave() {
        autoSaveSnapshot = nil
        try? FileManager.default.removeItem(at: autoSaveURL)
    }

    func resumeAutoSave() {
        guard let snap = autoSaveSnapshot else { return }
        restoreMatch(
            mode: snap.mode,
            aiLevel: snap.aiLevel,
            playerSide: snap.playerSide,
            initialFEN: snap.initialFEN,
            moves: snap.moves,
            legacyBoard: nil,
            legacyHistory: nil,
            savedID: snap.currentSaveID
        )
    }

    // MARK: - Load Game & FEN
    func loadGame(_ save: SavedGameSummary) {
        let detail = loadDetail(for: save.id)
        let initialFEN = detail?.initialFEN ?? save.lastFEN
        let moves = detail?.moves ?? []
        restoreMatch(
            mode: save.mode,
            aiLevel: save.aiLevel,
            playerSide: save.playerSide,
            initialFEN: initialFEN,
            moves: moves,
            legacyBoard: detail?.legacyBoard,
            legacyHistory: detail?.legacyHistory,
            savedID: save.isFinished ? nil : save.id
        )
    }

    @discardableResult
    func loadFromFEN(_ fenString: String, mode targetMode: GameMode = .local) -> Bool {
        let trimmed = fenString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let pos = try? Position(fen: trimmed) else { return false }
        restoreMatch(
            mode: targetMode == .pvp ? .local : targetMode,
            aiLevel: aiLevel,
            playerSide: pos.sideToMove,
            initialFEN: pos.toFEN(),
            moves: [],
            legacyBoard: nil,
            legacyHistory: nil,
            savedID: nil
        )
        return true
    }

    private func loadDetail(for id: UUID) -> SavedGameDetail? {
        guard let data = try? Data(contentsOf: gameDetailURL(for: id)) else { return nil }
        return try? JSONDecoder().decode(SavedGameDetail.self, from: data)
    }

    private func restoreMatch(
        mode targetMode: GameMode,
        aiLevel targetAILevel: Int,
        playerSide targetPlayerSide: Side,
        initialFEN: String,
        moves: [Move],
        legacyBoard: [[Piece?]]?,
        legacyHistory: [MoveRecord]?,
        savedID: UUID?
    ) {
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
        mode = targetMode == .pvp ? .local : targetMode
        aiLevel = targetAILevel
        playerSide = targetPlayerSide
        isLocalBoardFlipped = false
        hasStartedMatch = true
        currentSaveID = savedID
        hasRecordedCurrentFinishedMatch = false

        if !moves.isEmpty, let pos = try? Position(fen: initialFEN) {
            var currentBoard = pos.toBoard()
            var currentTurn = pos.sideToMove
            var rebuiltHistory: [MoveRecord] = []
            rebuiltHistory.reserveCapacity(moves.count)

            for move in moves {
                let captured = currentBoard[move.toR][move.toC]
                let notation = XiangqiEngine.toNotation(boardBefore: currentBoard, move: move)
                let nextBoard = XiangqiEngine.applyMove(currentBoard, move: move)
                let nextTurn = currentTurn.opposite
                let isCheck = XiangqiEngine.isInCheck(nextBoard, side: nextTurn)
                rebuiltHistory.append(
                    MoveRecord(
                        move: move,
                        side: currentTurn,
                        notation: notation,
                        captured: captured,
                        boardBefore: currentBoard,
                        boardAfter: nextBoard,
                        isCheck: isCheck
                    )
                )
                currentBoard = nextBoard
                currentTurn = nextTurn
            }
            board = currentBoard
            turn = currentTurn
            history = rebuiltHistory
        } else if let legacyBoard, let legacyHistory {
            board = legacyBoard
            turn = legacyHistory.last?.side.opposite ?? targetPlayerSide
            history = legacyHistory
        } else if let pos = try? Position(fen: initialFEN) {
            board = pos.toBoard()
            turn = pos.sideToMove
            history = []
        } else {
            board = XiangqiEngine.createInitialBoard()
            turn = .red
            history = []
        }

        lastMove = history.last?.move
        inCheckSide = XiangqiEngine.isInCheck(board, side: turn) ? turn : nil
        gameOver = XiangqiEngine.getLegalMoves(board, side: turn).isEmpty
        winner = gameOver ? turn.opposite : nil
        gameOverReason = gameOver ? (inCheckSide == nil ? "Hết nước đi" : "Chiếu bí") : ""
        if !gameOver, let repetition = XiangqiEngine.repetitionOutcome(history: history) {
            switch repetition {
            case .perpetualOffender(let offender):
                gameOver = true
                winner = offender.opposite
                gameOverReason = "Lặp chiếu/đuổi liên tục"
            case .draw:
                gameOver = true
                winner = nil
                gameOverReason = "Hòa do lặp thế cờ"
            }
        }
        hasRecordedCurrentFinishedMatch = gameOver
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

    // MARK: - Export Helpers
    func exportMovesText(for save: SavedGameSummary) -> String {
        guard let detail = loadDetail(for: save.id),
              let pos = try? Position(fen: detail.initialFEN) else {
            return save.lastFEN
        }
        var b = pos.toBoard()
        var lines: [String] = []
        for (idx, move) in detail.moves.enumerated() {
            let note = XiangqiEngine.toNotation(boardBefore: b, move: move)
            b = XiangqiEngine.applyMove(b, move: move)
            if idx % 2 == 0 {
                lines.append("\(idx / 2 + 1). \(note)")
            } else if let last = lines.popLast() {
                lines.append("\(last)  \(note)")
            }
        }
        return lines.isEmpty ? save.lastFEN : lines.joined(separator: "\n")
    }

    private func writeJSON<T: Encodable>(_ value: T, to url: URL) {
        if let data = try? JSONEncoder().encode(value) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
