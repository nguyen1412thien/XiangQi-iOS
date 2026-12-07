import Foundation
import SwiftUI
import Observation

extension GameViewModel {
    // MARK: - Coach & Chat
    func appendChat(
        sender: ChatMessage.Sender,
        text: String,
        senderName: String? = nil,
        isPrivateCoach: Bool = false,
        suggestedMove: Move? = nil
    ) {
        chatMessages.append(
            ChatMessage(
                sender: sender,
                text: text,
                senderName: senderName,
                isPrivateCoach: isPrivateCoach,
                suggestedMove: suggestedMove
            )
        )
        if sender != .user && !isChatOpen {
            unreadChatCount += 1
        }
    }

    func sendPrivateCoachPrompt(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard mode == .pvp, !trimmed.isEmpty, !isCoachTyping else { return }

        let session = gameSession
        let roomSession = self.roomSession
        let requestID = UUID()
        coachRequestID = requestID
        appendChat(sender: .user, text: trimmed, isPrivateCoach: true)
        SoundManager.shared.playChatSend()
        isCoachTyping = true
        coachHighlightMove = nil

        let boardSnap = board
        let turnSnap = turn
        let histSnap = history
        let pSide = playerSide
        let isOver = gameOver
        let key = geminiApiKey
        let lower = trimmed.lowercased()
        let isMoveSuggestion = lower.contains("gợi ý") || lower.contains("goi y")
            || lower.contains("đi đâu") || lower.contains("nên đi")
        let localReplyTask = key.isEmpty || !isMoveSuggestion ? nil : Task.detached(priority: .userInitiated) {
            XiangqiCoach.localAnswer(
                lower: lower,
                board: boardSnap,
                turn: turnSnap,
                history: histSnap,
                playerSide: pSide,
                gameOver: isOver
            )
        }

        Task {
            let reply: XiangqiCoach.CoachReply
            if let localReplyTask {
                let geminiReply = await XiangqiCoach.answerQuestion(
                    userText: trimmed,
                    board: boardSnap,
                    turn: turnSnap,
                    history: histSnap,
                    playerSide: pSide,
                    gameOver: isOver,
                    apiKey: key
                )
                let localReply = await localReplyTask.value
                if geminiReply.highlightMove == nil, let suggestedMove = localReply.highlightMove {
                    reply = XiangqiCoach.CoachReply(text: localReply.text, highlightMove: suggestedMove)
                } else {
                    reply = geminiReply
                }
            } else {
                reply = await XiangqiCoach.answerQuestion(
                    userText: trimmed,
                    board: boardSnap,
                    turn: turnSnap,
                    history: histSnap,
                    playerSide: pSide,
                    gameOver: isOver,
                    apiKey: key
                )
            }

            guard self.mode == .pvp, self.gameSession == session, self.roomSession == roomSession,
                  self.coachRequestID == requestID else { return }
            self.coachRequestID = nil
            self.isCoachTyping = false

            let positionUnchanged = self.board == boardSnap && self.turn == turnSnap
                && self.history == histSnap && self.gameOver == isOver
            let currentSuggestion = positionUnchanged ? reply.highlightMove : nil
            self.coachHighlightMove = currentSuggestion
            self.appendChat(sender: .coach, text: reply.text, isPrivateCoach: true, suggestedMove: currentSuggestion)
            SoundManager.shared.playCoachReply()
        }
    }

    func sendChatMessage(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if mode == .pvp {
            guard let rid = pvpRoomId, pendingPvpChat == nil else { return }
            let text = String(trimmed.unicodeScalars.prefix(400)).trimmingCharacters(in: .whitespacesAndNewlines)
            let message = ChatMessage(
                sender: .user,
                text: text,
                senderName: pvpPlayerLabel(for: playerSide),
                isPrivateCoach: false
            )
            pendingPvpChat = message
            pvpChatError = nil
            chatMessages.append(message)
            SoundManager.shared.playChatSend()
            let session = gameSession
            Task {
                do {
                    try await pvpService.sendChat(roomId: rid, text: message.text)
                    guard gameSession == session else { return }
                    if pendingPvpChat?.id == message.id {
                        pendingPvpChat = nil
                    }
                } catch {
                    guard gameSession == session, pendingPvpChat?.id == message.id else { return }
                    pendingPvpChat = nil
                    chatMessages.removeAll { $0.id == message.id }
                    pvpChatError = error.localizedDescription
                }
            }
            return
        }

        guard mode == .ai, !isCoachTyping else { return }
        let session = gameSession
        appendChat(sender: .user, text: trimmed)
        SoundManager.shared.playChatSend()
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
            self.appendChat(sender: .coach, text: reply.text, isPrivateCoach: true, suggestedMove: currentSuggestion)
            SoundManager.shared.playCoachReply()
        }
    }
}
