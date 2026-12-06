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
    let senderName: String?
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
    let hostName: String?
    let guestName: String?
    let redName: String?
    let blackName: String?
    let playersJoined: Int?
    let rematchOffer: PvPRematchOffer?
    let rematchResult: PvPRematchResult?

    var supportsRematch: Bool {
        gameId != nil && version != nil && hostSide != nil && guestSide != nil && playersJoined != nil
    }

    func side(for seat: PvPSeat) -> Side? {
        seat == .host ? hostSide : guestSide
    }

    func displayName(for side: Side) -> String? {
        let raw: String?
        switch side {
        case .red:
            raw = redName ?? (hostSide == .red ? hostName : guestSide == .red ? guestName : nil)
        case .black:
            raw = blackName ?? (hostSide == .black ? hostName : guestSide == .black ? guestName : nil)
        }
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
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
