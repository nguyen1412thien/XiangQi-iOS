import Foundation

struct SavedGameSummary: Identifiable, Codable, Equatable {
    static let currentSchemaVersion = 2

    let schemaVersion: Int
    let id: UUID
    var name: String
    let date: Date
    var updatedAt: Date
    let mode: GameMode
    let aiLevel: Int
    let playerSide: Side
    let turn: Side
    let moveCount: Int
    let lastFEN: String
    let isFinished: Bool
    let winner: Side?
    let gameOverReason: String

    init(
        schemaVersion: Int = Self.currentSchemaVersion,
        id: UUID,
        name: String,
        date: Date,
        updatedAt: Date? = nil,
        mode: GameMode,
        aiLevel: Int,
        playerSide: Side,
        turn: Side,
        moveCount: Int,
        lastFEN: String,
        isFinished: Bool = false,
        winner: Side? = nil,
        gameOverReason: String = ""
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.name = name
        self.date = date
        self.updatedAt = updatedAt ?? date
        self.mode = mode
        self.aiLevel = aiLevel
        self.playerSide = playerSide
        self.turn = turn
        self.moveCount = moveCount
        self.lastFEN = lastFEN
        self.isFinished = isFinished
        self.winner = winner
        self.gameOverReason = gameOverReason
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.id = try c.decode(UUID.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.date = try c.decode(Date.self, forKey: .date)
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? self.date
        self.mode = try c.decode(GameMode.self, forKey: .mode)
        self.aiLevel = try c.decodeIfPresent(Int.self, forKey: .aiLevel) ?? 5
        self.playerSide = try c.decodeIfPresent(Side.self, forKey: .playerSide) ?? .red
        self.turn = try c.decodeIfPresent(Side.self, forKey: .turn) ?? .red
        self.moveCount = try c.decodeIfPresent(Int.self, forKey: .moveCount) ?? 0
        self.lastFEN = try c.decodeIfPresent(String.self, forKey: .lastFEN)
            ?? XiangqiEngine.toFEN(XiangqiEngine.createInitialBoard(), turn: .red)
        self.isFinished = try c.decodeIfPresent(Bool.self, forKey: .isFinished) ?? false
        self.winner = try c.decodeIfPresent(Side.self, forKey: .winner)
        self.gameOverReason = try c.decodeIfPresent(String.self, forKey: .gameOverReason) ?? ""
    }
}

struct SavedGameDetail: Identifiable, Codable {
    static let currentSchemaVersion = 2

    let schemaVersion: Int
    let id: UUID
    let initialFEN: String
    let moves: [Move]
    let legacyBoard: [[Piece?]]?
    let legacyHistory: [MoveRecord]?

    init(
        schemaVersion: Int = Self.currentSchemaVersion,
        id: UUID,
        initialFEN: String,
        moves: [Move],
        legacyBoard: [[Piece?]]? = nil,
        legacyHistory: [MoveRecord]? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.initialFEN = initialFEN
        self.moves = moves
        self.legacyBoard = legacyBoard
        self.legacyHistory = legacyHistory
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.id = try c.decode(UUID.self, forKey: .id)
        self.initialFEN = try c.decodeIfPresent(String.self, forKey: .initialFEN)
            ?? XiangqiEngine.toFEN(XiangqiEngine.createInitialBoard(), turn: .red)
        self.moves = try c.decodeIfPresent([Move].self, forKey: .moves) ?? []
        self.legacyBoard = try c.decodeIfPresent([[Piece?]].self, forKey: .legacyBoard)
        self.legacyHistory = try c.decodeIfPresent([MoveRecord].self, forKey: .legacyHistory)
    }
}

struct AutoSaveSnapshot: Codable, Equatable {
    static let currentSchemaVersion = 2

    let schemaVersion: Int
    let savedAt: Date
    let mode: GameMode
    let aiLevel: Int
    let playerSide: Side
    let turn: Side
    let initialFEN: String
    let moves: [Move]
    let lastFEN: String
    let currentSaveID: UUID?

    var moveCount: Int { moves.count }

    init(
        schemaVersion: Int = Self.currentSchemaVersion,
        savedAt: Date = Date(),
        mode: GameMode,
        aiLevel: Int,
        playerSide: Side,
        turn: Side,
        initialFEN: String,
        moves: [Move],
        lastFEN: String,
        currentSaveID: UUID?
    ) {
        self.schemaVersion = schemaVersion
        self.savedAt = savedAt
        self.mode = mode
        self.aiLevel = aiLevel
        self.playerSide = playerSide
        self.turn = turn
        self.initialFEN = initialFEN
        self.moves = moves
        self.lastFEN = lastFEN
        self.currentSaveID = currentSaveID
    }
}

struct LegacySavedGame: Identifiable, Codable {
    let id: UUID
    let name: String
    let date: Date
    let mode: GameMode
    let aiLevel: Int
    let playerSide: Side
    let turn: Side
    let board: [[Piece?]]
    let history: [MoveRecord]
}
