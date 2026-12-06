import Foundation
import SwiftUI
import Observation

extension GameViewModel {
    // MARK: - PvP Room Handling
    func submitPvpMove(_ move: Move, notation: String) {
        guard canHumanInteract(), let roomId = pvpRoomId, let token = pvpToken else { return }
        pvpMoveError = nil
        let moveIndex = history.count
        let gameId = pvpRoom?.gameId
        let session = gameSession
        pvpMoveTask = Task {
            defer {
                if gameSession == session && !Task.isCancelled { pvpMoveTask = nil }
            }
            do {
                let room = try await pvpService.sendMove(roomId: roomId, token: token, gameId: gameId, move: move, notation: notation)
                guard !Task.isCancelled, gameSession == session else { return }
                applyPvpRoomState(room)
            } catch {
                let room = try? await pvpService.fetchRoom(roomId: roomId)
                guard !Task.isCancelled, gameSession == session else { return }
                if let room { applyPvpRoomState(room) }
                guard gameSession == session else { return }
                let confirmed = history.indices.contains(moveIndex)
                    && history[moveIndex].side == playerSide
                    && history[moveIndex].move == move
                if !confirmed, pvpRoom?.status == "playing" {
                    pvpMoveError = error.localizedDescription
                }
            }
        }
    }

    func resetPvpMoveRequest() {
        pvpMoveTask?.cancel()
        pvpMoveTask = nil
        pvpMoveError = nil
    }

    func createPvpRoom(hostSide: SidePreference, gameTimeSec: String, moveTimeoutSec: String) async {
        pvpError = nil
        let session = roomSession
        do {
            let response = try await pvpService.createRoom(hostSide: hostSide, gameTimeSec: gameTimeSec,
                                                          moveTimeoutSec: moveTimeoutSec,
                                                          playerName: effectivePvpDisplayName)
            guard !Task.isCancelled, roomSession == session else { return }
            if !enterPvpRoom(response, isHost: true) {
                pvpError = response.error ?? "Không tạo được phòng."
            }
        } catch {
            guard !Task.isCancelled, roomSession == session else { return }
            pvpError = "Lỗi kết nối server: \(error.localizedDescription)"
        }
    }

    func joinPvpRoom(roomId: String) async -> Bool {
        pvpError = nil
        let rid = roomId.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !rid.isEmpty else {
            pvpError = "Vui lòng nhập mã phòng."
            return false
        }
        let session = roomSession
        let savedToken = UserDefaults.standard.string(forKey: "xiangqi_pvp_token_\(rid)")
        do {
            let response = try await pvpService.joinRoom(roomId: rid, savedToken: savedToken,
                                                        playerName: effectivePvpDisplayName)
            guard !Task.isCancelled, roomSession == session else { return false }
            if enterPvpRoom(response, isHost: false) { return true }
            pvpError = response.error ?? "Không thể vào phòng."
        } catch {
            guard !Task.isCancelled, roomSession == session else { return false }
            pvpError = "Lỗi kết nối server: \(error.localizedDescription)"
        }
        return false
    }

    func enterPvpRoom(_ response: PvPCreateResponse, isHost: Bool) -> Bool {
        guard response.ok, let id = response.roomId, let token = response.playerToken,
              let side = response.side.flatMap(Side.init(rawValue:)) else { return false }

        leavePvpRoom()
        UserDefaults.standard.set(token, forKey: "xiangqi_pvp_token_\(id)")
        pvpRoomId = id
        pvpToken = token
        pvpSeat = response.role
        if pvpSeat == nil {
            if isHost || response.room?.hostSide == side { pvpSeat = .host }
            else if response.room?.guestSide == side { pvpSeat = .guest }
        }
        startNewGame(mode: .pvp)
        playerSide = side
        chatMessages = [ChatMessage(sender: .system, text: isHost
            ? "Đã tạo phòng **\(id)**. Chia sẻ mã phòng cho bạn bè để bắt đầu!"
            : "Đã vào phòng **\(id)** (Phe **\(side.displayName)**).")]
        if let room = response.room { applyPvpRoomState(room) }
        connectPvpRoom()
        return true
    }

    func connectPvpRoom() {
        guard mode == .pvp, let id = pvpRoomId else { return }
        let session = roomSession
        pvpService.connectStream(roomId: id) { [weak self] room in
            guard let self, self.roomSession == session else { return }
            self.applyPvpRoomState(room)
        }
    }

    func resumePvpRoom() async {
        guard mode == .pvp, pvpRoomId != nil else { return }
        connectPvpRoom()
        await refreshPvpRoom()
    }

    func suspendPvpRoom() {
        if mode == .pvp { pvpService.disconnectStream() }
    }

    func refreshPvpRoom() async {
        guard mode == .pvp, let id = pvpRoomId else { return }
        let session = roomSession
        guard let room = try? await pvpService.fetchRoom(roomId: id),
              !Task.isCancelled, roomSession == session else { return }
        applyPvpRoomState(room)
    }

    func leavePvpRoom() {
        roomSession = UUID()
        resetPvpGameRequests()
        pvpService.disconnectStream()
        pvpClockTask?.cancel()
        pvpClockTask = nil
        pvpRoomId = nil
        pvpToken = nil
        pvpRoom = nil
        pvpSeat = nil
        pvpSeenChatIds.removeAll()
        handledRematchOffers.removeAll()
        unreadChatCount = 0
    }

    func resetPvpGameRequests() {
        gameSession = UUID()
        coachRequestID = nil
        isCoachTyping = false
        resetPvpMoveRequest()
        if let pendingPvpChat {
            chatMessages.removeAll { $0.id == pendingPvpChat.id }
        }
        pendingPvpChat = nil
        pvpChatError = nil
        rematchRequestID = nil
        pvpRematchError = nil
        pvpRematchNotice = nil
    }
}
