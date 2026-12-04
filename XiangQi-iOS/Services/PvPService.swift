import Foundation

struct PvPRoomMove: Codable, Sendable, Equatable {
    let fromR: Int
    let fromC: Int
    let toR: Int
    let toC: Int
}

struct PvPRoomHistoryItem: Codable, Sendable, Equatable {
    let move: PvPRoomMove
    let side: String
    let notation: String?
}

enum PvPSeat: String, Codable, Sendable {
    case host, guest
}

struct PvPRematchOffer: Decodable, Sendable, Identifiable {
    let id: String
    let gameId: Int
    let fromSeat: PvPSeat
    let swapSides: Bool
    let expiresAtMs: Int64
}

struct PvPRematchResult: Decodable, Sendable {
    enum Outcome: String, Decodable, Sendable {
        case accepted, declined, cancelled, expired
    }

    let id: String
    let gameId: Int
    let fromSeat: PvPSeat
    let swapSides: Bool
    let expiresAtMs: Int64
    let status: Outcome
}

enum PvPRematchAction: Sendable {
    case offer(gameId: Int, swapSides: Bool, requestId: UUID)
    case accept(offerId: String)
    case decline(offerId: String)
    case cancel(offerId: String)

    func body(token: String) -> [String: Any] {
        switch self {
        case let .offer(gameId, swapSides, requestId):
            ["playerToken": token, "action": "offer", "gameId": gameId,
             "swapSides": swapSides, "requestId": requestId.uuidString]
        case let .accept(offerId):
            ["playerToken": token, "action": "accept", "offerId": offerId]
        case let .decline(offerId):
            ["playerToken": token, "action": "decline", "offerId": offerId]
        case let .cancel(offerId):
            ["playerToken": token, "action": "cancel", "offerId": offerId]
        }
    }
}

struct PvPChatItem: Codable, Sendable, Identifiable {
    let id: String
    let side: String?
    let fromSeat: PvPSeat?
    let text: String
}

struct PvPRoomState: Decodable, Sendable {
    let roomId: String
    let status: String
    let turn: String?
    let winner: String?
    let reason: String?
    let redTimeMs: Int?
    let blackTimeMs: Int?
    let moveTimeLeftMs: Int?
    let moveTimeoutSec: Int?
    let gameTimeSec: Int?
    let history: [PvPRoomHistoryItem]?
    let chat: [PvPChatItem]?
    let playersConnected: [String: Bool]?
    let version: Int?
    let gameId: Int?
    let hostSide: Side?
    let guestSide: Side?
    let playersJoined: Int?
    let rematchOffer: PvPRematchOffer?
    let rematchResult: PvPRematchResult?

    var supportsRematch: Bool {
        gameId != nil && version != nil && hostSide != nil && guestSide != nil && playersJoined != nil
    }

    func side(for seat: PvPSeat) -> Side? {
        seat == .host ? hostSide : guestSide
    }

    let moves: [PvPRoomHistoryItem]?
    let redTimeLeft: Double?
    let blackTimeLeft: Double?
    let moveTimeLeft: Double?
    let endReason: String?
}

struct PvPCreateResponse: Decodable, Sendable {
    let ok: Bool
    let error: String?
    let roomId: String?
    let playerToken: String?
    let side: String?
    let role: PvPSeat?
    let room: PvPRoomState?
}

@MainActor
final class PvPService {
    static let baseURL = "https://xiangqi-server-uwks.onrender.com"

    private var streamTask: Task<Void, Never>?
    private var fallbackTask: Task<Void, Never>?
    private var lastStreamUpdate: ContinuousClock.Instant?
    private let clock = ContinuousClock()

    private struct RoomResponse: Decodable {
        let ok: Bool
        let room: PvPRoomState?
        let error: String?
    }

    private struct RoomRequestError: LocalizedError {
        let errorDescription: String?
    }

    func createRoom(hostSide: SidePreference, gameTimeSec: String, moveTimeoutSec: String) async throws -> PvPCreateResponse {
        let url = URL(string: "\(Self.baseURL)/api/rooms")!
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "hostSide": hostSide.rawValue,
            "gameTimeSec": gameTimeSec,
            "moveTimeoutSec": moveTimeoutSec
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        return try JSONDecoder().decode(PvPCreateResponse.self, from: data)
    }

    func joinRoom(roomId: String, savedToken: String?) async throws -> PvPCreateResponse {
        let rid = roomId.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let url = URL(string: "\(Self.baseURL)/api/rooms/\(rid)/join")!
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["playerToken": savedToken as Any]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        return try JSONDecoder().decode(PvPCreateResponse.self, from: data)
    }

    func fetchRoom(roomId: String) async throws -> PvPRoomState? {
        let url = URL(string: "\(Self.baseURL)/api/rooms/\(roomId)")!
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        let (data, _) = try await URLSession.shared.data(for: request)
        struct Resp: Decodable { let ok: Bool; let room: PvPRoomState? }
        return try JSONDecoder().decode(Resp.self, from: data).room
    }

    func sendMove(roomId: String, token: String, gameId: Int?, move: Move, notation: String) async throws -> PvPRoomState {
        let url = URL(string: "\(Self.baseURL)/api/rooms/\(roomId)/move")!
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = [
            "playerToken": token,
            "move": ["fromR": move.fromR, "fromC": move.fromC, "toR": move.toR, "toC": move.toC],
            "notation": notation
        ]
        body["gameId"] = gameId
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        let response = try JSONDecoder().decode(RoomResponse.self, from: data)
        guard response.ok, let room = response.room else {
            throw RoomRequestError(errorDescription: response.error ?? "Không gửi được nước đi.")
        }
        return room
    }

    func sendChat(roomId: String, token: String, text: String) async throws -> PvPRoomState {
        let url = URL(string: "\(Self.baseURL)/api/rooms/\(roomId)/chat")!
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["playerToken": token, "text": text]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        let response = try JSONDecoder().decode(RoomResponse.self, from: data)
        guard response.ok, let room = response.room else {
            throw RoomRequestError(errorDescription: response.error ?? "Không gửi được tin nhắn.")
        }
        return room
    }

    func resign(roomId: String, token: String, gameId: Int?) async throws -> PvPRoomState {
        var body: [String: Any] = ["playerToken": token]
        body["gameId"] = gameId
        return try await sendRoomAction("resign", roomId: roomId, body: body,
                                        failure: "Không gửi được yêu cầu đầu hàng.")
    }

    func rematch(in room: PvPRoomState, token: String, action: PvPRematchAction) async throws -> PvPRoomState {
        guard room.supportsRematch else {
            throw RoomRequestError(errorDescription: "Máy chủ chưa hỗ trợ đánh lại trong phòng.")
        }
        return try await sendRoomAction("rematch", roomId: room.roomId, body: action.body(token: token),
                                        failure: "Không gửi được yêu cầu đánh lại.")
    }

    private func sendRoomAction(_ action: String, roomId: String, body: [String: Any],
                                failure: String) async throws -> PvPRoomState {
        let url = URL(string: "\(Self.baseURL)/api/rooms/\(roomId)/\(action)")!
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        let response = try JSONDecoder().decode(RoomResponse.self, from: data)
        guard response.ok, let room = response.room else {
            throw RoomRequestError(errorDescription: response.error ?? failure)
        }
        return room
    }

    func connectStream(roomId: String, onUpdate: @escaping @MainActor (PvPRoomState) -> Void) {
        disconnectStream()
        let url = URL(string: "\(Self.baseURL)/api/rooms/\(roomId)/events")!
        let decoder = JSONDecoder()
        streamTask = Task {
            while !Task.isCancelled {
                do {
                    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
                    request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    let (bytes, response) = try await URLSession.shared.bytes(for: request)
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                        throw URLError(.badServerResponse)
                    }
                    for try await line in bytes.lines {
                        guard !Task.isCancelled else { return }
                        if line.hasPrefix("data:"),
                           let room = try? decoder.decode(PvPRoomState.self, from: Data(line.dropFirst(5).utf8)) {
                            lastStreamUpdate = clock.now
                            onUpdate(room)
                        }
                    }
                } catch {
                    // Use room requests while the event stream is reconnecting.
                }
                guard !Task.isCancelled else { return }
                lastStreamUpdate = nil
                try? await Task.sleep(for: .seconds(1))
            }
        }

        fallbackTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                if let lastStreamUpdate, lastStreamUpdate.duration(to: clock.now) < .milliseconds(1600) {
                    continue
                }
                if let room = try? await fetchRoom(roomId: roomId), !Task.isCancelled {
                    onUpdate(room)
                }
            }
        }
    }

    func disconnectStream() {
        streamTask?.cancel()
        streamTask = nil
        fallbackTask?.cancel()
        fallbackTask = nil
        lastStreamUpdate = nil
    }
}
