import Foundation
import SwiftUI
import Observation

extension GameViewModel {
    // MARK: - Coach & Chat
    func appendChat(sender: ChatMessage.Sender, text: String, suggestedMove: Move? = nil) {
        chatMessages.append(ChatMessage(sender: sender, text: text, suggestedMove: suggestedMove))
        if sender != .user && !isChatOpen {
            unreadChatCount += 1
        }
    }

    func sendChatMessage(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        guard mode == .ai, !isCoachTyping else { return }
        let session = gameSession
        appendChat(sender: .user, text: trimmed)
        isCoachTyping = true
        let boardSnap = board
        let turnSnap = turn
        let histSnap = history
        let pSide = playerSide
        let isOver = gameOver
        let key = geminiApiKey

        Task {
            let reply = await XiangqiCoach.answerQuestion(
                userText: trimmed,
                board: boardSnap,
                turn: turnSnap,
                history: histSnap,
                playerSide: pSide,
                gameOver: isOver,
                apiKey: key
            )
            guard self.mode == .ai, self.gameSession == session else { return }
            self.isCoachTyping = false
            let currentSuggestion = self.board == boardSnap && self.turn == turnSnap && !self.gameOver
                ? reply.highlightMove : nil
            self.coachHighlightMove = currentSuggestion
            self.appendChat(sender: .coach, text: reply.text, suggestedMove: currentSuggestion)
        }
    }
}
