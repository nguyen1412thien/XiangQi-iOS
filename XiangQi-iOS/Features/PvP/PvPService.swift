import Foundation

@MainActor
final class PvPService {
    static let baseURL = "https://xiangqi-server-uwks.onrender.com"
    static let wsURL = URL(string: "wss://xiangqi-server-uwks.onrender.com/ws")!

    private var webSocketTask: URLSessionWebSocketTask?
    private var connectionLoopTask: Task<Void, Never>?
    private var receiveTask: Task<Void, Error>?
    private var pingTask: Task<Void, Never>?
    private var pendingRequests: [String: CheckedContinuation<Void, Error>] = [:]
    private var isConnected = false
    private var activeRoomId: String?
    private var activeToken: String?
    private var activePlayerName: String?
    private var onEvent: (@MainActor (PvPWSEvent) -> Void)?

    private struct RoomRequestError: LocalizedError {
        let errorDescription: String?
    }

    private struct WSEnvelopeHeader: Decodable {
        let type: String
        let requestId: String?
    }

    private struct WSErrorEnvelope: Decodable {
        let code: String?
        let message: String?
    }

    private struct ErrorPayload: Decodable {
        let error: String?
        let message: String?
    }

    // MARK: - HTTP Room Entry (Create / Join)

    func createRoom(hostSide: SidePreference, gameTimeSec: String, moveTimeoutSec: String, playerName: String? = nil) async throws -> PvPCreateResponse {
        let url = URL(string: "\(Self.baseURL)/api/rooms")!
        var req = URLRequest(url: url, timeoutInterval: 45)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = [
            "hostSide": hostSide.rawValue,
            "gameTimeSec": gameTimeSec,
            "moveTimeoutSec": moveTimeoutSec
        ]
        if let name = playerName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            body["playerName"] = name
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await performRoomHTTPRequest(req)
    }

    func joinRoom(roomId: String, savedToken: String?, playerName: String? = nil) async throws -> PvPCreateResponse {
        let rid = roomId.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let url = URL(string: "\(Self.baseURL)/api/rooms/\(rid)/join")!
        var req = URLRequest(url: url, timeoutInterval: 45)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = [:]
        if let savedToken, !savedToken.isEmpty {
            body["playerToken"] = savedToken
        }
        if let name = playerName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            body["playerName"] = name
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await performRoomHTTPRequest(req)
    }

    private func performRoomHTTPRequest(_ req: URLRequest) async throws -> PvPCreateResponse {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch let urlError as URLError {
            throw RoomRequestError(errorDescription: friendlyNetworkMessage(for: urlError))
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            if let errPayload = try? JSONDecoder().decode(ErrorPayload.self, from: data),
               let msg = errPayload.error ?? errPayload.message, !msg.isEmpty {
                throw RoomRequestError(errorDescription: msg)
            }
            if (502...504).contains(http.statusCode) {
                throw RoomRequestError(errorDescription: "Máy chủ đang khởi động lại, vui lòng thử lại sau vài giây.")
            }
            throw RoomRequestError(errorDescription: "Máy chủ trả lỗi HTTP \(http.statusCode).")
        }

        do {
            return try JSONDecoder().decode(PvPCreateResponse.self, from: data)
        } catch {
            throw RoomRequestError(errorDescription: "Máy chủ đang khởi động lại, vui lòng thử lại sau vài giây.")
        }
    }

    private func friendlyNetworkMessage(for error: URLError) -> String {
        switch error.code {
        case .timedOut:
            return "Kết nối tới máy chủ quá thời gian (có thể máy chủ đang khởi động). Vui lòng thử lại."
        case .notConnectedToInternet:
            return "Không có kết nối Internet. Vui lòng kiểm tra Wi-Fi hoặc dữ liệu di động."
        case .cannotConnectToHost, .cannotFindHost:
            return "Không thể kết nối tới máy chủ PvP. Vui lòng thử lại sau."
        case .networkConnectionLost:
            return "Kết nối mạng bị gián đoạn. Vui lòng thử lại."
        default:
            return error.localizedDescription
        }
    }

    // MARK: - WebSocket Lifecycle

    func connect(
        roomId: String,
        playerToken: String,
        playerName: String?,
        onEvent: @escaping @MainActor (PvPWSEvent) -> Void
    ) {
        disconnect()
        activeRoomId = roomId
        activeToken = playerToken
        activePlayerName = playerName
        self.onEvent = onEvent

        connectionLoopTask = Task { [weak self] in
            guard let self else { return }
            var backoffSeconds = 1

            while !Task.isCancelled {
                do {
                    let task = URLSession.shared.webSocketTask(with: Self.wsURL)
                    self.webSocketTask = task
                    task.resume()
                    self.isConnected = true

                    // Start receiveLoop concurrently BEFORE sendRoomJoin to avoid request/response deadlock.
                    let rxTask = Task<Void, Error> { [weak self] in
                        guard let self else { return }
                        try await self.receiveLoop(task: task)
                    }
                    self.receiveTask = rxTask

                    do {
                        try await self.sendRoomJoin(roomId: roomId, token: playerToken, playerName: playerName)
                    } catch {
                        rxTask.cancel()
                        throw error
                    }

                    backoffSeconds = 1
                    self.startPingLoop()

                    try await rxTask.value
                } catch {
                    if Task.isCancelled { break }
                }

                self.cleanupSocket(error: RoomRequestError(errorDescription: "Mất kết nối máy chủ PvP."))
                guard !Task.isCancelled else { break }

                try? await Task.sleep(for: .seconds(backoffSeconds))
                backoffSeconds = min(10, backoffSeconds * 2)
            }
        }
    }

    func disconnect() {
        connectionLoopTask?.cancel()
        connectionLoopTask = nil
        activeRoomId = nil
        activeToken = nil
        activePlayerName = nil
        onEvent = nil
        cleanupSocket(error: CancellationError())
    }

    func fetchRoom(roomId: String) async throws -> PvPRoomState {
        let rid = roomId.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let url = URL(string: "\(Self.baseURL)/api/rooms/\(rid)")!
        let req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        let response = try await performRoomHTTPRequest(req)
        guard response.ok, let room = response.room else {
            throw RoomRequestError(errorDescription: response.error ?? "Không tìm thấy phòng.")
        }
        return room
    }

    func refreshSnapshot() async {
        guard let roomId = activeRoomId, let token = activeToken else { return }
        if isConnected {
            do {
                try await sendRoomJoin(roomId: roomId, token: token, playerName: activePlayerName)
                return
            } catch {
                // Fall back to HTTP summary if WS request fails.
            }
        } else if let onEvent {
            connect(roomId: roomId, playerToken: token, playerName: activePlayerName, onEvent: onEvent)
        }
        if let room = try? await fetchRoom(roomId: roomId) {
            onEvent?(.snapshot(room))
        }
    }

    private func cleanupSocket(error: Error) {
        receiveTask?.cancel()
        receiveTask = nil
        pingTask?.cancel()
        pingTask = nil
        isConnected = false
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
        let pending = pendingRequests
        pendingRequests.removeAll()
        for (_, cont) in pending {
            cont.resume(throwing: error)
        }
    }

    private func startPingLoop() {
        pingTask?.cancel()
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(18))
                guard let self, !Task.isCancelled, self.isConnected else { break }
                let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
                try? await self.sendRawJSON(["type": "ping", "clientNowMs": nowMs])
            }
        }
    }

    private func sendRoomJoin(roomId: String, token: String, playerName: String?) async throws {
        var payload: [String: Any] = [
            "type": "room.join",
            "roomId": roomId,
            "playerToken": token,
            "asSpectator": false
        ]
        if let name = playerName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            payload["playerName"] = name
        }
        try await sendRequest(payload)
    }

    // MARK: - Client -> Server Commands

    func sendMove(roomId: String, gameId: Int?, move: Move) async throws {
        var payload: [String: Any] = [
            "type": "game.move",
            "roomId": roomId,
            "move": [
                "fromR": move.fromR,
                "fromC": move.fromC,
                "toR": move.toR,
                "toC": move.toC
            ]
        ]
        if let gameId { payload["gameId"] = gameId }
        try await sendRequest(payload)
    }

    func sendChat(roomId: String, text: String) async throws {
        try await sendRequest([
            "type": "chat.send",
            "roomId": roomId,
            "text": text
        ])
    }

    func resign(roomId: String, gameId: Int?) async throws {
        var payload: [String: Any] = [
            "type": "game.resign",
            "roomId": roomId
        ]
        if let gameId { payload["gameId"] = gameId }
        try await sendRequest(payload)
    }

    func rematch(in room: PvPRoomState, action: PvPRematchAction) async throws {
        guard room.supportsRematch else {
            throw RoomRequestError(errorDescription: "Máy chủ chưa hỗ trợ đánh lại trong phòng.")
        }
        try await sendRequest(action.wsPayload(roomId: room.roomId))
    }

    func offerDraw(roomId: String, gameId: Int?) async throws {
        var payload: [String: Any] = [
            "type": "game.draw_offer",
            "roomId": roomId
        ]
        if let gameId { payload["gameId"] = gameId }
        try await sendRequest(payload)
    }

    func respondDraw(roomId: String, gameId: Int?, accept: Bool) async throws {
        var payload: [String: Any] = [
            "type": "game.draw_respond",
            "roomId": roomId,
            "accept": accept
        ]
        if let gameId { payload["gameId"] = gameId }
        try await sendRequest(payload)
    }

    // MARK: - Send & Receive Helpers

    private func sendRawJSON(_ dict: [String: Any]) async throws {
        guard let task = webSocketTask, isConnected else {
            throw RoomRequestError(errorDescription: "Chưa kết nối máy chủ PvP.")
        }
        let data = try JSONSerialization.data(withJSONObject: dict)
        guard let text = String(data: data, encoding: .utf8) else {
            throw RoomRequestError(errorDescription: "Không thể mã hóa dữ liệu.")
        }
        try await task.send(.string(text))
    }

    private func sendRequest(_ payload: [String: Any]) async throws {
        guard isConnected else {
            throw RoomRequestError(errorDescription: "Đang kết nối lại máy chủ PvP...")
        }
        let requestId = UUID().uuidString
        var body = payload
        body["requestId"] = requestId

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            pendingRequests[requestId] = cont
            Task { [weak self] in
                guard let self else { return }
                do {
                    try await self.sendRawJSON(body)
                } catch {
                    if let c = self.pendingRequests.removeValue(forKey: requestId) {
                        c.resume(throwing: error)
                    }
                    return
                }
                try? await Task.sleep(for: .seconds(12))
                if let c = self.pendingRequests.removeValue(forKey: requestId) {
                    c.resume(throwing: RoomRequestError(errorDescription: "Quá thời gian phản hồi từ máy chủ."))
                }
            }
        }
    }

    private func receiveLoop(task: URLSessionWebSocketTask) async throws {
        let decoder = JSONDecoder()
        while !Task.isCancelled && webSocketTask === task {
            let message = try await task.receive()
            let data: Data
            switch message {
            case let .string(text):
                data = Data(text.utf8)
            case let .data(raw):
                data = raw
            @unknown default:
                continue
            }
            handleIncomingData(data, decoder: decoder)
        }
    }

    private func handleIncomingData(_ data: Data, decoder: JSONDecoder) {
        guard let header = try? decoder.decode(WSEnvelopeHeader.self, from: data) else { return }

        if header.type == "error" {
            let errorPayload = try? decoder.decode(WSErrorEnvelope.self, from: data)
            let err = RoomRequestError(errorDescription: errorPayload?.message ?? "Lỗi từ máy chủ.")
            if let reqId = header.requestId, let cont = pendingRequests.removeValue(forKey: reqId) {
                cont.resume(throwing: err)
            }
            return
        }

        if let reqId = header.requestId, let cont = pendingRequests.removeValue(forKey: reqId) {
            cont.resume()
        }

        switch header.type {
        case "ack", "pong":
            break
        case "room.snapshot":
            do {
                let room = try decoder.decode(PvPRoomState.self, from: data)
                onEvent?(.snapshot(room))
            } catch {
                #if DEBUG
                print("[PvP WS] decode \(header.type) failed: \(error)")
                #endif
            }
        case "game.moved":
            do {
                let ev = try decoder.decode(PvPMovedEvent.self, from: data)
                onEvent?(.moved(ev))
            } catch {
                #if DEBUG
                print("[PvP WS] decode \(header.type) failed: \(error)")
                #endif
            }
        case "game.ended":
            do {
                let ev = try decoder.decode(PvPEndedEvent.self, from: data)
                onEvent?(.ended(ev))
            } catch {
                #if DEBUG
                print("[PvP WS] decode \(header.type) failed: \(error)")
                #endif
            }
        case "chat.message":
            do {
                let ev = try decoder.decode(PvPChatEvent.self, from: data)
                onEvent?(.chat(ev))
            } catch {
                #if DEBUG
                print("[PvP WS] decode \(header.type) failed: \(error)")
                #endif
            }
        case "game.rematch_updated":
            do {
                let ev = try decoder.decode(PvPRematchUpdatedEvent.self, from: data)
                onEvent?(.rematchUpdated(ev))
            } catch {
                #if DEBUG
                print("[PvP WS] decode \(header.type) failed: \(error)")
                #endif
            }
        case "player.presence":
            do {
                let ev = try decoder.decode(PvPPresenceEvent.self, from: data)
                onEvent?(.presence(ev))
            } catch {
                #if DEBUG
                print("[PvP WS] decode \(header.type) failed: \(error)")
                #endif
            }
        case "game.draw_updated":
            do {
                let ev = try decoder.decode(PvPDrawUpdatedEvent.self, from: data)
                onEvent?(.drawUpdated(ev))
            } catch {
                #if DEBUG
                print("[PvP WS] decode \(header.type) failed: \(error)")
                #endif
            }
        default:
            break
        }
    }
}
