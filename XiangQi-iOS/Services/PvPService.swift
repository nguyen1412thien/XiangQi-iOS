import Foundation

struct PvPRoomMove: Codable, Sendable {
    let fromR: Int
    let fromC: Int
    let toR: Int
    let toC: Int
}

struct PvPRoomHistoryItem: Codable, Sendable {
    let move: PvPRoomMove
    let side: String
    let notation: String?
}

struct PvPChatItem: Codable, Sendable, Identifiable {
    let id: String
    let side: String?
    let text: String
}

struct PvPRoomState: Codable, Sendable {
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
}

struct PvPCreateResponse: Codable, Sendable {
    let ok: Bool
    let error: String?
    let roomId: String?
    let playerToken: String?
    let side: String?
    let room: PvPRoomState?
}

@MainActor
final class PvPService {
    static let baseURL = "https://xiangqi-server-uwks.onrender.com"

    private var streamTask: Task<Void, Never>?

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
        let (data, _) = try await URLSession.shared.data(from: url)
        struct Resp: Codable { let ok: Bool; let room: PvPRoomState? }
        return try JSONDecoder().decode(Resp.self, from: data).room
    }

    func sendMove(roomId: String, token: String, move: Move, notation: String) async throws -> PvPRoomState? {
        let url = URL(string: "\(Self.baseURL)/api/rooms/\(roomId)/move")!
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "playerToken": token,
            "move": ["fromR": move.fromR, "fromC": move.fromC, "toR": move.toR, "toC": move.toC],
            "notation": notation
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        struct Resp: Codable { let ok: Bool; let room: PvPRoomState? }
        return try JSONDecoder().decode(Resp.self, from: data).room
    }

    func sendChat(roomId: String, token: String, text: String) async throws -> PvPRoomState? {
        let url = URL(string: "\(Self.baseURL)/api/rooms/\(roomId)/chat")!
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["playerToken": token, "text": text]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        struct Resp: Codable { let ok: Bool; let room: PvPRoomState? }
        return try JSONDecoder().decode(Resp.self, from: data).room
    }

    func resign(roomId: String, token: String) async throws -> PvPRoomState? {
        let url = URL(string: "\(Self.baseURL)/api/rooms/\(roomId)/resign")!
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["playerToken": token]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: req)
        struct Resp: Codable { let ok: Bool; let room: PvPRoomState? }
        return try JSONDecoder().decode(Resp.self, from: data).room
    }

    func connectStream(roomId: String, onUpdate: @escaping @MainActor (PvPRoomState) -> Void) {
        disconnectStream()
        let url = URL(string: "\(Self.baseURL)/api/rooms/\(roomId)/events")!
        streamTask = Task {
            while !Task.isCancelled {
                do {
                    var req = URLRequest(url: url)
                    req.timeoutInterval = 60
                    let (bytes, _) = try await URLSession.shared.bytes(for: req)
                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        if line.hasPrefix("data:") {
                            let jsonStr = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                            if let data = jsonStr.data(using: .utf8),
                               let room = try? JSONDecoder().decode(PvPRoomState.self, from: data) {
                                await MainActor.run { onUpdate(room) }
                            }
                        }
                    }
                } catch {
                    if Task.isCancelled { break }
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        }
    }

    func disconnectStream() {
        streamTask?.cancel()
        streamTask = nil
    }
}
