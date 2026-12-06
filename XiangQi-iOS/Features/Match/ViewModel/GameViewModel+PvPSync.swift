import Foundation
import SwiftUI
import Observation

extension GameViewModel {
    func offerRematch(swapSides: Bool) {
        guard canOfferRematch, let gameId = pvpRoom?.gameId else { return }
        sendRematch(.offer(gameId: gameId, swapSides: swapSides, requestId: UUID()))
    }

    func respondToRematch(_ offer: PvPRematchOffer, accept: Bool) {
        guard visibleRematchOffer?.id == offer.id, !sentRematchOffer(offer) else { return }
        sendRematch(accept ? .accept(offerId: offer.id) : .decline(offerId: offer.id))
    }

    func cancelRematch(_ offer: PvPRematchOffer) {
        guard visibleRematchOffer?.id == offer.id, sentRematchOffer(offer) else { return }
        sendRematch(.cancel(offerId: offer.id))
    }

    func sendRematch(_ action: PvPRematchAction) {
        guard !isSendingRematch, let room = pvpRoom, room.supportsRematch, let token = pvpToken,
              pvpSeat != nil else { return }
        let request = UUID()
        let session = gameSession
        rematchRequestID = request
        pvpRematchError = nil
        Task {
            defer {
                if rematchRequestID == request { rematchRequestID = nil }
            }
            do {
                let updated = try await pvpService.rematch(in: room, token: token, action: action)
                guard gameSession == session else { return }
                applyPvpRoomState(updated)
            } catch {
                guard gameSession == session else { return }
                await refreshPvpRoom()
                guard gameSession == session else { return }
                let offerResolved: Bool
                switch action {
                case .offer: offerResolved = pvpRoom?.rematchOffer?.fromSeat == pvpSeat
                case .accept: offerResolved = false
                case let .decline(id):
                    offerResolved = pvpRoom?.rematchResult?.id == id && pvpRoom?.rematchResult?.status == .declined
                case let .cancel(id):
                    offerResolved = pvpRoom?.rematchResult?.id == id && pvpRoom?.rematchResult?.status == .cancelled
                }
                if !offerResolved { pvpRematchError = error.localizedDescription }
            }
        }
    }

    func applyPvpRoomState(_ room: PvPRoomState) {
        guard mode == .pvp, pvpRoomId == room.roomId else { return }
        let previousRoom = pvpRoom
        if let currentVersion = previousRoom?.version,
           (room.version.map { $0 < currentVersion } ?? true) { return }
        if let currentGame = previousRoom?.gameId,
           (room.gameId.map { $0 < currentGame } ?? true) { return }

        let gameChanged = previousRoom != nil && room.gameId != previousRoom?.gameId
        let legacyRestart = room.gameId == nil && room.status == "playing" && previousRoom?.status == "finished"
        if gameChanged || legacyRestart {
            resetPvpGameRequests()
            startNewGame(mode: .pvp)
        }
        if let pvpSeat, let side = room.side(for: pvpSeat), side != playerSide {
            playerSide = side
            selectedSquare = nil
            legalMovesForSelected = []
        }

        pvpRoom = room
        if room.status == "playing",
           previousRoom?.status != "playing" || gameChanged {
            openingAnimationID = UUID()
            SoundManager.shared.playGameStart()
        }
        if let result = room.rematchResult, handledRematchOffers.insert(result.id).inserted {
            switch result.status {
            case .accepted: pvpRematchNotice = nil
            case .declined: pvpRematchNotice = "Lời mời đánh lại đã bị từ chối."
            case .cancelled: pvpRematchNotice = "Lời mời đánh lại đã bị hủy."
            case .expired: pvpRematchNotice = "Lời mời đánh lại đã hết hạn."
            }
            pvpRematchError = nil
        } else if room.rematchOffer != nil {
            pvpRematchNotice = nil
        }

        for message in room.chat ?? [] where pvpSeenChatIds.insert(message.id).inserted {
            let fromMe = message.fromSeat.map { $0 == pvpSeat } ?? (Side(rawValue: message.side ?? "") == playerSide)
            if fromMe, pendingPvpChat?.text == message.text {
                pendingPvpChat = nil
            } else {
                let isSys = message.side == "sys"
                let displayText: String
                if !fromMe, !isSys,
                   let oppName = message.senderName ?? room.displayName(for: playerSide.opposite),
                   !oppName.isEmpty {
                    displayText = "**\(oppName)**: \(message.text)"
                } else {
                    displayText = message.text
                }
                appendChat(sender: fromMe ? .user : isSys ? .system : .opponent, text: displayText)
            }
        }

        pvpRedTimeMs = room.redTimeMs ?? room.redTimeLeft.map { Int($0 * 1000) } ?? 0
        pvpBlackTimeMs = room.blackTimeMs ?? room.blackTimeLeft.map { Int($0 * 1000) } ?? 0
        pvpMoveTimeLeftMs = room.moveTimeLeftMs ?? room.moveTimeLeft.map { Int($0 * 1000) }

        let serverHistory = room.moves ?? room.history ?? []
        let previousHistory = previousRoom?.moves ?? previousRoom?.history ?? []
        turn = room.turn.flatMap(Side.init(rawValue:)) ?? turn
        if gameChanged || legacyRestart || serverHistory != previousHistory || serverHistory.count != history.count {
            selectedSquare = nil
            legalMovesForSelected = []
            coachHighlightMove = nil
            pvpMoveError = nil
            var rebuiltBoard = XiangqiEngine.createInitialBoard()
            var rebuiltHistory: [MoveRecord] = []
            for item in serverHistory {
                let m = Move(fromR: item.move.fromR, fromC: item.move.fromC, toR: item.move.toR, toC: item.move.toC)
                let side = Side(rawValue: item.side) ?? .red
                let cap = rebuiltBoard[m.toR][m.toC]
                let note = item.notation ?? XiangqiEngine.toNotation(boardBefore: rebuiltBoard, move: m)
                let nextB = XiangqiEngine.applyMove(rebuiltBoard, move: m)
                let chk = XiangqiEngine.isInCheck(nextB, side: side.opposite)
                rebuiltHistory.append(MoveRecord(move: m, side: side, notation: note, captured: cap, boardBefore: rebuiltBoard, boardAfter: nextB, isCheck: chk))
                rebuiltBoard = nextB
            }
            board = rebuiltBoard
            history = rebuiltHistory
            if let replayIndex, replayIndex > history.count || history.isEmpty {
                jumpToReplay(history.isEmpty ? nil : history.count, singleStep: false)
            }
            lastMove = rebuiltHistory.last?.move
            inCheckSide = XiangqiEngine.isInCheck(board, side: turn) ? turn : nil
            if !gameChanged, !legacyRestart, rebuiltHistory.count > previousHistory.count, let last = rebuiltHistory.last {
                pendingMoveAudio = replayIndex == nil ? last : nil
                if replayIndex == nil { pendingMoveAudioRecords[last.id] = last }
            }
        }

        if room.status == "finished" && !gameOver {
            let winSide = room.winner.flatMap { Side(rawValue: $0) }
            let reason: String
            let endReason = room.endReason ?? room.reason ?? ""
            switch endReason {
            case "perpetual":
                reason = "Lặp chiếu/đuổi liên tục"
            case "draw_repetition":
                reason = "Hòa do lặp thế cờ"
            case "checkmate":
                reason = "Chiếu bí"
            case "stalemate":
                reason = "Hết nước đi"
            case "resign":
                reason = "Đầu hàng"
            default:
                reason = endReason.isEmpty ? "Kết thúc" : endReason
            }
            finishGame(winner: winSide, reason: reason)
        }

        startPvpClockTickerIfNeeded()
    }

    func startPvpClockTickerIfNeeded() {
        pvpClockTask?.cancel()
        guard mode == .pvp, pvpRoom?.status == "playing", !gameOver else { return }
        pvpClockTask = Task {
            while !Task.isCancelled && pvpRoom?.status == "playing" && !gameOver {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { break }
                if turn == .red && pvpRedTimeMs > 0 { pvpRedTimeMs = max(0, pvpRedTimeMs - 1000) }
                if turn == .black && pvpBlackTimeMs > 0 { pvpBlackTimeMs = max(0, pvpBlackTimeMs - 1000) }
                if let mLeft = pvpMoveTimeLeftMs, mLeft > 0 {
                    pvpMoveTimeLeftMs = max(0, mLeft - 1000)
                }
            }
        }
    }
}
