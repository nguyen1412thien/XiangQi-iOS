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
        guard !isSendingRematch, let room = pvpRoom, room.supportsRematch,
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
                try await pvpService.rematch(in: room, action: action)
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

    func handlePvpEvent(_ event: PvPWSEvent) {
        switch event {
        case let .snapshot(room):
            applyPvpRoomState(room)
        case let .moved(ev):
            applyPvpMovedEvent(ev)
        case let .ended(ev):
            applyPvpEndedEvent(ev)
        case let .chat(ev):
            applyPvpChatMessage(ev.message, room: pvpRoom, playSound: true)
        case let .rematchUpdated(ev):
            applyPvpRematchUpdatedEvent(ev)
        case let .presence(ev):
            applyPvpPresenceEvent(ev)
        case let .drawUpdated(ev):
            applyPvpDrawUpdatedEvent(ev)
        }
    }

    func applyPvpRoomState(_ room: PvPRoomState) {
        guard mode == .pvp, pvpRoomId == room.roomId else { return }
        let previousRoom = pvpRoom
        let transitionedFromWaiting = previousRoom?.status == "waiting" && (room.status == "countdown" || room.status == "playing")
        if !transitionedFromWaiting,
           let currentVersion = previousRoom?.version,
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
        handleRematchResultNotice(room.rematchResult, hasOffer: room.rematchOffer != nil)

        for message in room.chat ?? [] {
            applyPvpChatMessage(message, room: room, playSound: previousRoom != nil)
        }

        let defaultGameMs = max(0, (room.gameTimeSec ?? 0) * 1000)
        let defaultMoveMs: Int? = (room.moveTimeoutSec ?? 0) > 0 ? (room.moveTimeoutSec ?? 0) * 1000 : nil
        let syncedRedMs = room.redTimeLeftMs ?? room.redTimeMs ?? room.redTimeLeft.map { Int($0 * 1000) } ?? defaultGameMs
        let syncedBlackMs = room.blackTimeLeftMs ?? room.blackTimeMs ?? room.blackTimeLeft.map { Int($0 * 1000) } ?? defaultGameMs
        let syncedMoveMs = room.moveTimeLeftMs ?? room.moveTimeLeft.map { Int($0 * 1000) } ?? defaultMoveMs
        syncPvpClock(redMs: syncedRedMs, blackMs: syncedBlackMs, moveMs: syncedMoveMs, restartTicker: false)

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
            let endReason = room.endReason ?? room.reason ?? ""
            finishGame(winner: winSide, reason: pvpEndReasonText(endReason))
        }

        if room.status == "countdown" {
            let remainingMs = room.countdownRemainingMs
                ?? max(0, Int((room.countdownEndsAtMs ?? 0) - (room.serverNowMs ?? 0)))
            startPvpCountdown(remainingMs: remainingMs)
        } else {
            stopPvpCountdown()
        }

        startPvpClockTickerIfNeeded()
    }

    func stopPvpCountdown() {
        pvpCountdownTask?.cancel()
        pvpCountdownTask = nil
        pvpCountdownDeadline = nil
        pvpCountdownRemainingSec = nil
    }

    func startPvpCountdown(remainingMs: Int) {
        pvpCountdownTask?.cancel()
        let deadline = Date().addingTimeInterval(Double(max(0, remainingMs)) / 1000.0)
        pvpCountdownDeadline = deadline
        pvpCountdownRemainingSec = min(5, max(1, Int(ceil(Double(max(1, remainingMs)) / 1000.0))))
        let session = gameSession
        pvpCountdownTask = Task { [weak self] in
            while let self, !Task.isCancelled,
                  self.mode == .pvp,
                  self.pvpRoom?.status == "countdown",
                  self.gameSession == session {
                let left = max(0, deadline.timeIntervalSinceNow)
                if left > 0 {
                    let sec = min(5, max(1, Int(ceil(left))))
                    if sec != self.pvpCountdownRemainingSec {
                        self.pvpCountdownRemainingSec = sec
                    }
                } else {
                    await self.refreshPvpRoom()
                    break
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func applyPvpMovedEvent(_ ev: PvPMovedEvent) {
        guard mode == .pvp, pvpRoomId == ev.roomId, var room = pvpRoom else { return }
        if let curVer = room.version, let newVer = ev.version, newVer <= curVer { return }
        if let gId = ev.gameId, let curGId = room.gameId, gId != curGId {
            Task { await refreshPvpRoom() }
            return
        }

        let m = Move(fromR: ev.move.fromR, fromC: ev.move.fromC, toR: ev.move.toR, toC: ev.move.toC)
        guard board[m.fromR][m.fromC] != nil else {
            Task { await refreshPvpRoom() }
            return
        }

        let movingSide = Side(rawValue: ev.side) ?? turn
        let cap = board[m.toR][m.toC]
        let note = ev.notation ?? XiangqiEngine.toNotation(boardBefore: board, move: m)
        let nextB = XiangqiEngine.applyMove(board, move: m)
        let nextTurn = ev.turn.flatMap(Side.init(rawValue:)) ?? movingSide.opposite
        let chk = ev.inCheck ?? XiangqiEngine.isInCheck(nextB, side: nextTurn)

        let record = MoveRecord(
            move: m, side: movingSide, notation: note, captured: cap,
            boardBefore: board, boardAfter: nextB, isCheck: chk
        )
        board = nextB
        history.append(record)
        selectedSquare = nil
        legalMovesForSelected = []
        coachHighlightMove = nil
        pvpMoveError = nil
        lastMove = m
        turn = nextTurn
        inCheckSide = chk ? nextTurn : nil
        if replayIndex == nil {
            pendingMoveAudio = record
            pendingMoveAudioRecords[record.id] = record
        }

        room.version = ev.version ?? room.version
        room.turn = ev.turn ?? nextTurn.rawValue
        room.redTimeLeftMs = ev.redTimeLeftMs ?? room.redTimeLeftMs
        room.blackTimeLeftMs = ev.blackTimeLeftMs ?? room.blackTimeLeftMs
        room.moveTimeLeftMs = ev.moveTimeLeftMs
        room.drawOffer = ev.drawOffer
        room.serverNowMs = ev.serverNowMs ?? room.serverNowMs
        pvpRoom = room

        let nextRedMs = ev.redTimeLeftMs ?? pvpRedTimeMs
        let nextBlackMs = ev.blackTimeLeftMs ?? pvpBlackTimeMs
        let fallbackMoveMs: Int? = (room.moveTimeoutSec ?? 0) > 0 ? (room.moveTimeoutSec ?? 0) * 1000 : nil
        let nextMoveMs = ev.moveTimeLeftMs ?? fallbackMoveMs
        syncPvpClock(redMs: nextRedMs, blackMs: nextBlackMs, moveMs: nextMoveMs, restartTicker: true)
    }

    private func applyPvpEndedEvent(_ ev: PvPEndedEvent) {
        guard mode == .pvp, pvpRoomId == ev.roomId, var room = pvpRoom else { return }
        if let gId = ev.gameId, let curGId = room.gameId, gId != curGId { return }
        room.status = "finished"
        room.winner = ev.winner
        room.endReason = ev.endReason
        room.repetitionReason = ev.repetitionReason
        room.version = ev.version ?? room.version
        room.redTimeLeftMs = ev.redTimeLeftMs ?? room.redTimeLeftMs
        room.blackTimeLeftMs = ev.blackTimeLeftMs ?? room.blackTimeLeftMs
        room.moveTimeLeftMs = ev.moveTimeLeftMs ?? room.moveTimeLeftMs
        pvpRoom = room
        let nextRedMs = ev.redTimeLeftMs ?? pvpRedTimeMs
        let nextBlackMs = ev.blackTimeLeftMs ?? pvpBlackTimeMs
        let nextMoveMs = ev.moveTimeLeftMs ?? pvpMoveTimeLeftMs
        syncPvpClock(redMs: nextRedMs, blackMs: nextBlackMs, moveMs: nextMoveMs, restartTicker: false)

        if !gameOver {
            let winSide = ev.winner.flatMap { Side(rawValue: $0) }
            finishGame(winner: winSide, reason: pvpEndReasonText(ev.endReason ?? ""))
        }
        pvpClockTask?.cancel()
    }

    private func applyPvpChatMessage(_ message: PvPChatItem, room: PvPRoomState?, playSound: Bool = false) {
        guard pvpSeenChatIds.insert(message.id).inserted else { return }
        let fromMe: Bool
        if let pvpSeat, let msgSeat = message.fromSeat {
            fromMe = msgSeat == pvpSeat
        } else {
            fromMe = Side(rawValue: message.side ?? "") == playerSide
        }
        if fromMe {
            if pendingPvpChat?.text == message.text {
                pendingPvpChat = nil
                return
            }
            if pendingPvpChat == nil,
               let lastUserMsg = chatMessages.last(where: { $0.sender == .user && !$0.isPrivateCoach }),
               lastUserMsg.text == message.text {
                return
            }
        }
        let isSys = message.side == "sys"
        let resolvedSenderName: String?
        if isSys {
            resolvedSenderName = nil
        } else {
            let serverName = message.senderName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !serverName.isEmpty {
                resolvedSenderName = serverName
            } else if fromMe {
                resolvedSenderName = pvpPlayerLabel(for: playerSide)
            } else {
                let senderSide = message.side.flatMap(Side.init(rawValue:))
                    ?? message.fromSeat.flatMap { room?.side(for: $0) }
                    ?? playerSide.opposite
                resolvedSenderName = room?.displayName(for: senderSide) ?? pvpPlayerLabel(for: playerSide.opposite)
            }
        }
        appendChat(
            sender: fromMe ? .user : isSys ? .system : .opponent,
            text: message.text,
            senderName: resolvedSenderName,
            isPrivateCoach: false
        )
        if playSound && !fromMe && !isSys {
            SoundManager.shared.playChatReceive()
        }
    }

    private func applyPvpRematchUpdatedEvent(_ ev: PvPRematchUpdatedEvent) {
        guard mode == .pvp, pvpRoomId == ev.roomId, var room = pvpRoom else { return }
        room.version = ev.version ?? room.version
        room.rematchOffer = ev.rematchOffer
        room.rematchResult = ev.rematchResult
        handleRematchResultNotice(ev.rematchResult, hasOffer: ev.rematchOffer != nil)

        if let newGame = ev.newGame {
            resetPvpGameRequests()
            startNewGame(mode: .pvp)
            room.gameId = newGame.gameId
            room.status = newGame.status ?? "playing"
            room.countdownEndsAtMs = newGame.countdownEndsAtMs
            room.countdownRemainingMs = newGame.countdownRemainingMs
            room.serverNowMs = ev.serverNowMs ?? room.serverNowMs
            room.turn = newGame.turn ?? "r"
            room.winner = nil
            room.endReason = nil
            room.repetitionReason = nil
            room.drawOffer = nil
            room.moves = []
            room.rematchOffer = nil
            if let hs = newGame.hostSide { room.hostSide = hs }
            if let gs = newGame.guestSide { room.guestSide = gs }
            if let pvpSeat, let side = room.side(for: pvpSeat) {
                playerSide = side
            }
            turn = Side(rawValue: room.turn ?? "r") ?? .red
            let defaultGameMs = max(0, (room.gameTimeSec ?? 0) * 1000)
            let defaultMoveMs: Int? = (room.moveTimeoutSec ?? 0) > 0 ? (room.moveTimeoutSec ?? 0) * 1000 : nil
            let nextRedMs = newGame.redTimeLeftMs ?? defaultGameMs
            let nextBlackMs = newGame.blackTimeLeftMs ?? defaultGameMs
            let nextMoveMs = newGame.moveTimeLeftMs ?? defaultMoveMs
            pvpRoom = room
            openingAnimationID = UUID()
            SoundManager.shared.playGameStart()
            syncPvpClock(redMs: nextRedMs, blackMs: nextBlackMs, moveMs: nextMoveMs, restartTicker: room.status == "playing")
            if room.status == "countdown" {
                let remainingMs = room.countdownRemainingMs
                    ?? max(0, Int((room.countdownEndsAtMs ?? 0) - (room.serverNowMs ?? 0)))
                startPvpCountdown(remainingMs: remainingMs)
            } else {
                stopPvpCountdown()
            }
        } else {
            pvpRoom = room
        }
    }

    private func applyPvpPresenceEvent(_ ev: PvPPresenceEvent) {
        guard mode == .pvp, pvpRoomId == ev.roomId, var room = pvpRoom else { return }
        let opponentArrived = room.status == "waiting"
            && ((ev.playersJoined ?? 0) >= 2 || (ev.seat != pvpSeat && ev.online))
        if !opponentArrived {
            room.version = ev.version ?? room.version
        }
        if let joined = ev.playersJoined { room.playersJoined = joined }
        var pres = room.presence ?? PvPPresence(hostOnline: false, guestOnline: false)
        switch ev.seat {
        case .host: pres.hostOnline = ev.online
        case .guest: pres.guestOnline = ev.online
        }
        room.presence = pres
        pvpRoom = room
        if opponentArrived {
            Task { await refreshPvpRoom() }
        }
    }

    private func applyPvpDrawUpdatedEvent(_ ev: PvPDrawUpdatedEvent) {
        guard mode == .pvp, pvpRoomId == ev.roomId, var room = pvpRoom else { return }
        room.version = ev.version ?? room.version
        room.drawOffer = ev.drawOffer
        pvpRoom = room
    }

    private func handleRematchResultNotice(_ result: PvPRematchResult?, hasOffer: Bool) {
        if let result, handledRematchOffers.insert(result.id).inserted {
            switch result.status {
            case .accepted: pvpRematchNotice = nil
            case .declined: pvpRematchNotice = "Lời mời đánh lại đã bị từ chối."
            case .cancelled: pvpRematchNotice = "Lời mời đánh lại đã bị hủy."
            case .expired: pvpRematchNotice = "Lời mời đánh lại đã hết hạn."
            }
            pvpRematchError = nil
        } else if hasOffer {
            pvpRematchNotice = nil
        }
    }

    private func pvpEndReasonText(_ endReason: String) -> String {
        switch endReason {
        case "perpetual": return "Lặp chiếu/đuổi liên tục"
        case "draw_repetition": return "Hòa do lặp thế cờ"
        case "checkmate": return "Chiếu bí"
        case "stalemate": return "Hết nước đi"
        case "resign": return "Đầu hàng"
        case "draw": return "Thỏa thuận hòa"
        case "timeout_game": return "Hết thời gian trận"
        case "timeout_move": return "Hết thời gian nước đi"
        default: return endReason.isEmpty ? "Kết thúc" : endReason
        }
    }

    func syncPvpClock(redMs: Int, blackMs: Int, moveMs: Int?, restartTicker: Bool) {
        let clampedRed = max(0, redMs)
        let clampedBlack = max(0, blackMs)
        let clampedMove = moveMs.map { max(0, $0) }
        pvpAnchorRedTimeMs = clampedRed
        pvpAnchorBlackTimeMs = clampedBlack
        pvpAnchorMoveTimeLeftMs = clampedMove
        pvpClockAnchorDate = Date()
        pvpRedTimeMs = clampedRed
        pvpBlackTimeMs = clampedBlack
        pvpMoveTimeLeftMs = clampedMove
        if restartTicker {
            startPvpClockTickerIfNeeded()
        }
    }

    func startPvpClockTickerIfNeeded() {
        pvpClockTask?.cancel()
        pvpClockTask = nil
        guard mode == .pvp, pvpRoom?.status == "playing", !gameOver else { return }
        if pvpClockAnchorDate == nil {
            pvpClockAnchorDate = Date()
            pvpAnchorRedTimeMs = pvpRedTimeMs
            pvpAnchorBlackTimeMs = pvpBlackTimeMs
            pvpAnchorMoveTimeLeftMs = pvpMoveTimeLeftMs
        }
        let session = gameSession
        pvpClockTask = Task {
            var requestedTimeoutSync = false
            while !Task.isCancelled, mode == .pvp, pvpRoom?.status == "playing", !gameOver, gameSession == session {
                try? await Task.sleep(for: .milliseconds(250))
                if Task.isCancelled || gameSession != session { break }
                guard let anchor = pvpClockAnchorDate else { continue }
                let elapsedMs = max(0, Int(Date().timeIntervalSince(anchor) * 1000))
                let hasGameTimer = (pvpRoom?.gameTimeSec ?? 0) > 0
                let hasMoveTimer = (pvpRoom?.moveTimeoutSec ?? 0) > 0

                if hasGameTimer {
                    if turn == .red {
                        let next = max(0, pvpAnchorRedTimeMs - elapsedMs)
                        if (next + 999) / 1000 != (pvpRedTimeMs + 999) / 1000 || next == 0 {
                            pvpRedTimeMs = next
                        }
                    } else {
                        let next = max(0, pvpAnchorBlackTimeMs - elapsedMs)
                        if (next + 999) / 1000 != (pvpBlackTimeMs + 999) / 1000 || next == 0 {
                            pvpBlackTimeMs = next
                        }
                    }
                }

                if hasMoveTimer, let anchorMove = pvpAnchorMoveTimeLeftMs {
                    let nextMove = max(0, anchorMove - elapsedMs)
                    if pvpMoveTimeLeftMs.map({ (nextMove + 999) / 1000 != ($0 + 999) / 1000 }) ?? true || nextMove == 0 {
                        pvpMoveTimeLeftMs = nextMove
                    }
                }

                let activeGameZero = hasGameTimer && (turn == .red ? pvpRedTimeMs == 0 : pvpBlackTimeMs == 0)
                let moveZero = hasMoveTimer && (pvpMoveTimeLeftMs ?? 1) == 0
                if (activeGameZero || moveZero) && !requestedTimeoutSync {
                    requestedTimeoutSync = true
                    Task { await refreshPvpRoom() }
                }
            }
        }
    }
}
