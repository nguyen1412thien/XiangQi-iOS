import Foundation
import SwiftUI
import Observation

extension GameViewModel {
    // MARK: - Replay
    func undoLastMove() {
        guard canUndoMove else { return }
        let removed: [MoveRecord]
        if mode == .ai {
            guard let playerMoveIndex = history.lastIndex(where: { $0.side == playerSide }) else { return }
            removed = Array(history[playerMoveIndex...])
            history.removeSubrange(playerMoveIndex...)
        } else {
            guard let lastRecord = history.popLast() else { return }
            removed = [lastRecord]
        }
        guard let record = removed.first else { return }

        cancelCoachPrecompute()
        let previousDisplayedBoard = displayedBoard
        aiTask?.cancel()
        aiTask = nil
        aiRequestID = nil
        gameSession = UUID()
        stopAutoReplay()
        replayIndex = nil
        pendingMoveAudio = nil
        pendingMoveAudioRecords.removeAll()
        pendingReplayForwardAudio = nil
        pendingReplayBackwardAudio = nil
        if gameOver, mode == .ai, let winStreakBeforeGameOver {
            winStreak = winStreakBeforeGameOver
            self.winStreakBeforeGameOver = nil
        }

        board = record.boardBefore
        turn = record.side
        lastMove = history.last?.move
        if previousDisplayedBoard != board {
            pendingUndoAudio = PendingUndoEvent(records: removed)
        } else {
            pendingUndoAudio = nil
            SoundManager.shared.playMove()
        }
        isCoachTyping = false
        selectedSquare = nil
        legalMovesForSelected = []
        coachHighlightMove = nil
        inCheckSide = XiangqiEngine.isInCheck(board, side: turn) ? turn : nil
        gameOver = false
        winner = nil
        gameOverReason = ""
        isAIThinking = false
        autoSaveCurrentMatch()
    }

    func playUndoMoveAudio(id: UUID) {
        if replayIndex != nil {
            guard let event = pendingReplayBackwardAudio,
                  event.id == id,
                  event.record.boardBefore == displayedBoard else { return }
            pendingReplayBackwardAudio = nil
            playRecordAudio(event.record, includeCheckCue: false)
            return
        }

        guard let event = pendingUndoAudio,
              event.id == id,
              event.records.first?.boardBefore == board else { return }
        pendingUndoAudio = nil
        SoundManager.shared.playMove()
    }

    func jumpToReplay(_ idx: Int?, singleStep: Bool = true) {
        let previousPly = replayIndex ?? history.count
        stopAutoReplay()
        pendingReplayForwardAudio = nil
        pendingReplayBackwardAudio = nil
        pendingUndoAudio = nil
        if idx != nil {
            pendingMoveAudio = nil
            pendingMoveAudioRecords.removeAll()
        }
        guard !history.isEmpty else {
            replayIndex = nil
            return
        }
        if let idx {
            let nextIndex = min(max(0, idx), history.count)
            if singleStep {
                if nextIndex == previousPly + 1, nextIndex > 0 {
                    pendingReplayForwardAudio = PendingAudioEvent(record: history[nextIndex - 1])
                } else if nextIndex == previousPly - 1, previousPly > 0 {
                    pendingReplayBackwardAudio = PendingAudioEvent(record: history[previousPly - 1])
                }
            }
            replayIndex = nextIndex
        } else {
            replayIndex = nil
        }
    }

    func toggleAutoReplay() {
        if isAutoReplaying {
            stopAutoReplay()
            return
        }
        guard !history.isEmpty else { return }
        isAutoReplaying = true
        pendingMoveAudio = nil
        pendingReplayForwardAudio = nil
        pendingReplayBackwardAudio = nil
        pendingUndoAudio = nil
        pendingMoveAudioRecords.removeAll()
        if replayIndex == nil || replayIndex == history.count {
            replayIndex = 0
        }
        autoReplayTask = Task {
            while !Task.isCancelled && isAutoReplaying {
                try? await Task.sleep(for: .milliseconds(850))
                if Task.isCancelled { break }
                let cur = replayIndex ?? 0
                let nextIndex = min(cur + 1, history.count)
                pendingReplayBackwardAudio = nil
                if nextIndex == cur + 1 {
                    pendingReplayForwardAudio = PendingAudioEvent(record: history[cur])
                }
                replayIndex = nextIndex
                if replayIndex == history.count {
                    stopAutoReplay()
                    break
                }
            }
        }
    }

    func stopAutoReplay() {
        isAutoReplaying = false
        autoReplayTask?.cancel()
        autoReplayTask = nil
    }
}
