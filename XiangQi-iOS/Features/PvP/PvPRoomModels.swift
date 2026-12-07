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

struct PvPPresence: Codable, Sendable, Equatable {
    var hostOnline: Bool
    var guestOnline: Bool
}

struct PvPRematchOffer: Decodable, Sendable {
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

    func wsPayload(roomId: String) -> [String: Any] {
        switch self {
        case let .offer(gameId, swapSides, _):
            return [
                "type": "game.rematch",
                "roomId": roomId,
                "action": "offer",
                "gameId": gameId,
                "swapSides": swapSides
            ]
        case let .accept(offerId):
            return [
                "type": "game.rematch",
                "roomId": roomId,
                "action": "accept",
                "offerId": offerId
            ]
        case let .decline(offerId):
            return [
                "type": "game.rematch",
                "roomId": roomId,
                "action": "decline",
                "offerId": offerId
            ]
        case let .cancel(offerId):
            return [
                "type": "game.rematch",
                "roomId": roomId,
                "action": "cancel",
                "offerId": offerId
            ]
        }
    }
}

struct PvPChatItem: Codable, Sendable, Identifiable {
    let id: String
    let side: String?
    let fromSeat: PvPSeat?
    let senderName: String?
    let text: String
    let ts: String?
}

struct PvPRoomState: Decodable, Sendable {
    let roomId: String
    var status: String
    var turn: String?
    var winner: String?
    var reason: String?
    let redTimeMs: Int?
    let blackTimeMs: Int?
    var redTimeLeftMs: Int?
    var blackTimeLeftMs: Int?
    var moveTimeLeftMs: Int?
    let moveTimeoutSec: Int?
    let gameTimeSec: Int?
    let history: [PvPRoomHistoryItem]?
    var chat: [PvPChatItem]?
    let playersConnected: [String: Bool]?
    var presence: PvPPresence?
    var version: Int?
    var gameId: Int?
    var hostSide: Side?
    var guestSide: Side?
    var hostName: String?
    var guestName: String?
    var redName: String?
    var blackName: String?
    var playersJoined: Int?
    var drawOffer: String?
    var serverNowMs: Int64?
    var countdownEndsAtMs: Int64?
    var countdownRemainingMs: Int?
    var rematchOffer: PvPRematchOffer?
    var rematchResult: PvPRematchResult?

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

    var moves: [PvPRoomHistoryItem]?
    let redTimeLeft: Double?
    let blackTimeLeft: Double?
    let moveTimeLeft: Double?
    var endReason: String?
    var repetitionReason: String?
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

// MARK: - WebSocket Events

struct PvPMovedEvent: Decodable, Sendable {
    let roomId: String
    let gameId: Int?
    let version: Int?
    let serverNowMs: Int64?
    let move: PvPRoomMove
    let side: String
    let notation: String?
    let inCheck: Bool?
    let turn: String?
    let redTimeLeftMs: Int?
    let blackTimeLeftMs: Int?
    let moveTimeLeftMs: Int?
    let drawOffer: String?
}

struct PvPEndedEvent: Decodable, Sendable {
    let roomId: String
    let gameId: Int?
    let version: Int?
    let serverNowMs: Int64?
    let winner: String?
    let endReason: String?
    let repetitionReason: String?
    let redTimeLeftMs: Int?
    let blackTimeLeftMs: Int?
    let moveTimeLeftMs: Int?
}

struct PvPChatEvent: Decodable, Sendable {
    let roomId: String
    let version: Int?
    let serverNowMs: Int64?
    let message: PvPChatItem
}

struct PvPNewGameState: Decodable, Sendable {
    let gameId: Int
    let status: String?
    let countdownEndsAtMs: Int64?
    let countdownRemainingMs: Int?
    let hostSide: Side?
    let guestSide: Side?
    let turn: String?
    let redTimeLeftMs: Int?
    let blackTimeLeftMs: Int?
    let moveTimeLeftMs: Int?
}

struct PvPRematchUpdatedEvent: Decodable, Sendable {
    let roomId: String
    let gameId: Int?
    let version: Int?
    let serverNowMs: Int64?
    let rematchOffer: PvPRematchOffer?
    let rematchResult: PvPRematchResult?
    let newGame: PvPNewGameState?
}

struct PvPPresenceEvent: Decodable, Sendable {
    let roomId: String
    let version: Int?
    let serverNowMs: Int64?
    let seat: PvPSeat
    let online: Bool
    let playersJoined: Int?
}

struct PvPDrawUpdatedEvent: Decodable, Sendable {
    let roomId: String
    let gameId: Int?
    let version: Int?
    let serverNowMs: Int64?
    let drawOffer: String?
}

enum PvPWSEvent: Sendable {
    case snapshot(PvPRoomState)
    case moved(PvPMovedEvent)
    case ended(PvPEndedEvent)
    case chat(PvPChatEvent)
    case rematchUpdated(PvPRematchUpdatedEvent)
    case presence(PvPPresenceEvent)
    case drawUpdated(PvPDrawUpdatedEvent)
}
