import Foundation
import SwiftUI
import Observation

extension GameViewModel {
    func startNewGame(mode: GameMode? = nil, preferredSide: Side? = nil) {
        cancelCoachPrecompute()
        aiTask?.cancel()
        aiTask = nil
        aiRequestID = nil
        stopAutoReplay()
        if let newMode = mode {
            if self.mode == .pvp && newMode != .pvp {
                leavePvpRoom()
            }
            self.mode = newMode
        }

        if self.mode != .pvp { gameSession = UUID() }
        winStreakBeforeGameOver = nil
        isCoachTyping = false

        board = XiangqiEngine.createInitialBoard()
        turn = .red
        history = []
        pendingMoveAudio = nil
        pendingMoveAudioRecords.removeAll()
        pendingReplayForwardAudio = nil
        pendingReplayBackwardAudio = nil
        pendingUndoAudio = nil
        gameOver = false
        winner = nil
        gameOverReason = ""
        isAIThinking = false
        selectedSquare = nil
        legalMovesForSelected = []
        lastMove = nil
        coachHighlightMove = nil
        inCheckSide = nil
        replayIndex = nil
        isLocalBoardFlipped = false
        hasStartedMatch = true
        currentSaveID = nil
        hasRecordedCurrentFinishedMatch = false

        if self.mode != .pvp {
            stopPvpCountdown()
            XiangqiAI.shared.resetSession()
            openingAnimationID = UUID()
            SoundManager.shared.playGameStart()
        }

        if self.mode == .ai {
            if let preferredSide {
                playerSide = preferredSide
            } else {
                switch sidePreference {
                case .random: playerSide = Bool.random() ? .red : .black
                case .red: playerSide = .red
                case .black: playerSide = .black
                }
            }
            if turn != playerSide {
                triggerAIMove()
            } else {
                precomputeCoachSuggestion()
            }
        } else if self.mode == .local {
            playerSide = preferredSide ?? .red
        }
    }

    func flipBoard() {
        guard mode == .local else { return }
        isLocalBoardFlipped.toggle()
    }

    func canHumanInteract() -> Bool {
        guard replayIndex == nil, !gameOver else { return false }
        switch mode {
        case .ai: return !isAIThinking && turn == playerSide
        case .local: return true
        case .pvp:
            guard let room = pvpRoom, room.status == "playing", pvpMoveTask == nil else { return false }
            return turn == playerSide
        }
    }

    func clearSelection() {
        guard selectedSquare != nil || !legalMovesForSelected.isEmpty else { return }
        selectedSquare = nil
        legalMovesForSelected = []
    }

    func handlePieceDrag(from origin: BoardSquare, to destination: BoardSquare) {
        guard canHumanInteract(), origin != destination else { return }
        let legal = XiangqiEngine.getLegalMovesForSquare(board, r: origin.r, c: origin.c)
        guard let move = legal.first(where: { $0.toR == destination.r && $0.toC == destination.c }) else {
            SoundManager.shared.playInvalidMove()
            return
        }
        executeMove(move, isRemoteOrAI: false)
    }

    func handleSquareTap(r: Int, c: Int) {
        guard canHumanInteract() else { return }

        if let sel = selectedSquare {
            if sel.r == r && sel.c == c {
                clearSelection()
                return
            }
            if let move = legalMovesForSelected.first(where: { $0.toR == r && $0.toC == c }) {
                executeMove(move, isRemoteOrAI: false)
                return
            }
        }

        if let piece = board[r][c], piece.side == turn {
            selectedSquare = BoardSquare(r: r, c: c)
            legalMovesForSelected = XiangqiEngine.getLegalMovesForSquare(board, r: r, c: c)
            SoundManager.shared.playSelect()
        } else {
            if selectedSquare != nil { SoundManager.shared.playInvalidMove() }
            clearSelection()
        }
    }

    func executeMove(_ move: Move, isRemoteOrAI: Bool) {
        pendingReplayForwardAudio = nil
        pendingReplayBackwardAudio = nil
        pendingUndoAudio = nil
        let boardBefore = board
        let movingSide = turn
        let captured = boardBefore[move.toR][move.toC]
        let notation = XiangqiEngine.toNotation(boardBefore: boardBefore, move: move)
        if mode == .pvp {
            submitPvpMove(move, notation: notation)
            return
        }
        cancelCoachPrecompute()
        let nextBoard = XiangqiEngine.applyMove(boardBefore, move: move)
        let oppSide = movingSide.opposite
        let oppInCheck = XiangqiEngine.isInCheck(nextBoard, side: oppSide)

        board = nextBoard
        turn = oppSide
        lastMove = move
        selectedSquare = nil
        legalMovesForSelected = []
        coachHighlightMove = nil
        inCheckSide = oppInCheck ? oppSide : nil

        let record = MoveRecord(
            move: move,
            side: movingSide,
            notation: notation,
            captured: captured,
            boardBefore: boardBefore,
            boardAfter: nextBoard,
            isCheck: oppInCheck
        )
        history.append(record)

        pendingMoveAudio = record
        pendingMoveAudioRecords[record.id] = record

        // Check mate / stalemate
        if !XiangqiEngine.hasLegalMove(nextBoard, side: oppSide) {
            finishGame(winner: movingSide, reason: oppInCheck ? "Chiếu bí" : "Hết nước đi")
        } else if let repetition = XiangqiEngine.repetitionOutcome(history: history) {
            switch repetition {
            case .perpetualOffender(let offender):
                finishGame(winner: offender.opposite, reason: "Lặp chiếu/đuổi liên tục")
            case .draw:
                finishGame(winner: nil, reason: "Hòa do lặp thế cờ")
            }
        }
        if !gameOver {
            autoSaveCurrentMatch()
        }

        if mode == .ai && !gameOver && !isRemoteOrAI {
            // Evaluate move quality for coach reaction in background
            let session = gameSession
            let prevHistory = Array(history.dropLast())
            let apiKey = geminiApiKey
            let pSide = playerSide
            let histSnap = history
            let turnSnap = turn
            let boardSnap = board

            Task.detached(priority: .utility) {
                if let eval = XiangqiAI.shared.evaluateMoveWithAnalysis(
                    boardBefore: boardBefore,
                    actualMove: move,
                    playerSide: movingSide,
                    recentHistory: prevHistory
                ), eval.drop >= 240 {
                    let bestNote = XiangqiEngine.toNotation(boardBefore: boardBefore, move: eval.bestAnalysis.move)
                    if bestNote != notation {
                        let reaction = await XiangqiCoach.reactToBadMove(
                            actualNotation: notation,
                            bestNotation: bestNote,
                            drop: eval.drop,
                            board: boardSnap,
                            turn: turnSnap,
                            history: histSnap,
                            playerSide: pSide,
                            apiKey: apiKey
                        )
                        await MainActor.run {
                            guard self.mode == .ai, self.gameSession == session else { return }
                            self.appendChat(sender: .coach, text: reaction)
                        }
                    }
                }
            }

            if turn != playerSide {
                triggerAIMove()
            }
        } else if isRemoteOrAI {
            precomputeCoachSuggestion()
        }
    }

    func setCoachPrecomputeActive(_ active: Bool) {
        isCoachPrecomputeActive = active
        if active {
            precomputeCoachSuggestion()
        } else {
            cancelCoachPrecompute()
        }
    }

    func cancelCoachPrecompute() {
        coachPrecomputeTask?.cancel()
        coachPrecomputeTask = nil
    }

    func precomputeCoachSuggestion() {
        let isActiveMatch = mode == .ai || (mode == .pvp && pvpRoom?.status == "playing")
        guard isCoachPrecomputeActive, isActiveMatch, turn == playerSide, !gameOver,
              coachPrecomputeTask == nil, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }

        coachPrecomputeTask = Task.detached(priority: .utility) { [board, turn, history] in
            _ = XiangqiAI.shared.analyzeForCoach(board: board, side: turn, recentHistory: history)
        }
    }

    func triggerAIMove() {
        isAIThinking = true
        let boardSnap = board
        let aiSide = playerSide.opposite
        let level = aiLevel
        let notes = history.map(\.notation)
        let recentHistory = Array(history.suffix(12))
        let session = gameSession
        let requestID = UUID()
        aiRequestID = requestID

        aiTask?.cancel()
        aiTask = Task.detached(priority: .userInitiated) {
            let moveStart = ContinuousClock.now
            // Yield briefly so the player's move animation frame starts immediately
            try? await Task.sleep(for: .milliseconds(50))
            if Task.isCancelled { return }
            let move = XiangqiAI.shared.chooseBestMove(
                board: boardSnap,
                aiSide: aiSide,
                level: level,
                historyNotations: notes,
                recentHistory: recentHistory
            )
            if Task.isCancelled { return }
            // Wait for the player's move flight + landing animation to finish before applying AI's move
            let elapsed = moveStart.duration(to: .now)
            let minDelay = Duration.milliseconds(560)
            if elapsed < minDelay {
                try? await Task.sleep(for: minDelay - elapsed)
            }
            if Task.isCancelled { return }
            await MainActor.run {
                guard !Task.isCancelled,
                      self.aiRequestID == requestID,
                      self.gameSession == session,
                      self.mode == .ai,
                      !self.gameOver,
                      self.turn == aiSide,
                      self.board == boardSnap else { return }
                self.aiRequestID = nil
                self.isAIThinking = false
                if let move {
                    self.executeMove(move, isRemoteOrAI: true)
                }
            }
        }
    }

    func resignGame() {
        guard !gameOver else { return }
        if mode == .pvp {
            guard let room = pvpRoom else { return }
            let session = gameSession
            Task {
                do {
                    try await pvpService.resign(roomId: room.roomId, gameId: room.gameId)
                } catch {
                    guard gameSession == session else { return }
                    pvpMoveError = error.localizedDescription
                    await refreshPvpRoom()
                }
            }
            return
        }
        let loseSide = (mode == .local) ? turn : playerSide
        finishGame(winner: loseSide.opposite, reason: "Đầu hàng")
    }

    func playRecordAudio(_ record: MoveRecord, includeCheckCue: Bool) {
        if includeCheckCue && record.isCheck {
            SoundManager.shared.playCheck()
            if record.captured != nil {
                SoundManager.shared.playCapture(isCheck: true)
            } else {
                SoundManager.shared.playMove(isCheck: true)
            }
        } else if record.captured != nil {
            SoundManager.shared.playCapture()
        } else {
            SoundManager.shared.playMove()
        }
    }

    func playMoveAudio(id: UUID) {
        if replayIndex != nil {
            guard let event = pendingReplayForwardAudio,
                  event.id == id,
                  event.record.boardAfter == displayedBoard else { return }
            pendingReplayForwardAudio = nil
            playRecordAudio(event.record, includeCheckCue: true)
            return
        }

        guard let record = pendingMoveAudioRecords.removeValue(forKey: id) else { return }
        let isCurrentMove = pendingMoveAudio?.id == id
        if isCurrentMove { pendingMoveAudio = nil }

        playRecordAudio(record, includeCheckCue: true)

        if gameOver && isCurrentMove {
            SoundManager.shared.playGameOver(win: winner.map { $0 == playerSide })
        }
    }

    func finishGame(winner: Side?, reason: String) {
        cancelCoachPrecompute()
        aiTask?.cancel()
        aiTask = nil
        aiRequestID = nil
        gameOver = true
        self.winner = winner
        gameOverReason = reason
        isAIThinking = false

        if moveAudioID == nil || pendingMoveAudio?.boardAfter != board {
            SoundManager.shared.playGameOver(win: winner.map { $0 == playerSide })
        }

        if mode == .ai, let winner {
            if winStreakBeforeGameOver == nil {
                winStreakBeforeGameOver = winStreak
            }
            if winner == playerSide {
                winStreak += 1
            } else {
                winStreak = 0
            }
        }
        clearAutoSave()
        recordFinishedMatchToHistory()
    }
}
