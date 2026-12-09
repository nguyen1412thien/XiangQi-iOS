import Foundation
import SwiftUI
import Observation

@MainActor
@Observable
final class GameViewModel {
    // MARK: - Persisted Settings
    var visualTheme: VisualTheme {
        didSet {
            UserDefaults.standard.set(visualTheme.rawValue, forKey: "xiangqi_visual_theme")
            SoundManager.shared.theme = visualTheme
        }
    }
    var pieceStyle: PieceStyle {
        didSet { UserDefaults.standard.set(pieceStyle.rawValue, forKey: "xiangqi_piece_style") }
    }
    var isSoundEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isSoundEnabled, forKey: "xiangqi_sound_enabled")
            SoundManager.shared.isEnabled = isSoundEnabled
        }
    }
    var isHapticsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isHapticsEnabled, forKey: "xiangqi_haptics_enabled")
            SoundManager.shared.isHapticsEnabled = isHapticsEnabled
        }
    }
    var checkVoice: CheckVoice {
        didSet {
            UserDefaults.standard.set(checkVoice.rawValue, forKey: "xiangqi_check_voice")
            SoundManager.shared.checkVoice = checkVoice
        }
    }
    var aiLevel: Int {
        didSet { UserDefaults.standard.set(aiLevel, forKey: "xiangqi_ai_level") }
    }
    var sidePreference: SidePreference {
        didSet { UserDefaults.standard.set(sidePreference.rawValue, forKey: "xiangqi_side_pref") }
    }
    var geminiApiKey: String {
        didSet { UserDefaults.standard.set(geminiApiKey, forKey: "xiangqi_gemini_key") }
    }
    var winStreak: Int {
        didSet { UserDefaults.standard.set(winStreak, forKey: "xiangqi_win_streak") }
    }
    var pvpDisplayName: String {
        didSet { UserDefaults.standard.set(pvpDisplayName, forKey: "xiangqi_pvp_display_name") }
    }

    var effectivePvpDisplayName: String {
        let trimmed = pvpDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Kỳ thủ" }
        return String(trimmed.prefix(20))
    }

    func pvpPlayerLabel(for side: Side) -> String {
        if mode == .pvp, pvpRoom?.status == "waiting", side != playerSide {
            return "Đang chờ..."
        }
        if let serverName = pvpRoom?.displayName(for: side) {
            return serverName
        }
        if mode == .pvp, side == playerSide {
            return effectivePvpDisplayName
        }
        return side.displayName
    }

    struct PendingUndoEvent {
        let id = UUID()
        /// Các record bị lùi, theo thứ tự thời gian (cũ → mới).
        let records: [MoveRecord]
    }

    struct PendingAudioEvent {
        let id = UUID()
        let record: MoveRecord
    }

    // MARK: - Game State
    var pendingMoveAudio: MoveRecord?
    var pendingMoveAudioRecords: [UUID: MoveRecord] = [:]
    var pendingReplayForwardAudio: PendingAudioEvent?
    var pendingReplayBackwardAudio: PendingAudioEvent?
    var pendingUndoAudio: PendingUndoEvent?
    var moveAudioID: UUID? {
        replayIndex == nil ? pendingMoveAudio?.id : pendingReplayForwardAudio?.id
    }
    var moveIsCheck: Bool {
        replayIndex == nil ? (pendingMoveAudio?.isCheck ?? (inCheckSide != nil))
            : (pendingReplayForwardAudio?.record.isCheck ?? false)
    }
    var undoMoves: [Move] {
        if replayIndex == nil {
            return pendingUndoAudio?.records.map(\.move) ?? []
        }
        return pendingReplayBackwardAudio.map { [$0.record.move] } ?? []
    }
    var undoMoveAudioID: UUID? {
        replayIndex == nil ? pendingUndoAudio?.id : pendingReplayBackwardAudio?.id
    }

    var mode: GameMode = .ai
    var hasStartedMatch = false
    var hasActiveMatch: Bool {
        guard hasStartedMatch else { return false }
        if mode == .pvp { return pvpRoomId != nil }
        return true
    }
    var board: [[Piece?]] = XiangqiEngine.createInitialBoard()
    var turn: Side = .red
    var playerSide: Side = .red
    var history: [MoveRecord] = []
    var gameOver: Bool = false
    var winner: Side? = nil
    var gameOverReason: String = ""
    var isAIThinking: Bool = false
    var canUndoMove: Bool {
        switch mode {
        case .pvp:
            return false
        case .local:
            return !history.isEmpty
        case .ai:
            return history.contains { $0.side == playerSide }
        }
    }
    var winStreakBeforeGameOver: Int?

    // Selection & Highlights
    var selectedSquare: BoardSquare? = nil
    var legalMovesForSelected: [Move] = []
    var lastMove: Move? = nil
    var coachHighlightMove: Move? = nil
    var inCheckSide: Side? = nil

    // Replay State (nil = live)
    var replayIndex: Int? = nil
    var isAutoReplaying: Bool = false
    var autoReplayTask: Task<Void, Never>?

    // Coach & Chat
    var chatMessages: [ChatMessage] = [
        ChatMessage(
            sender: .coach,
            text: "Chào bạn! Cứ đánh cờ trên bàn gỗ nhé — bạn có thể hỏi mình bất cứ lúc nào như **\"Gợi ý nước đi\"**, **\"Đánh giá thế cờ\"**, hoặc hỏi về **Pháo đầu, Bình phong mã...**"
        )
    ]
    var isCoachTyping: Bool = false
    var unreadChatCount: Int = 0
    var isChatOpen = false
    var pvpChatError: String?
    var pendingPvpChat: ChatMessage?

    // Saved Games & Auto-Save
    var savedGames: [SavedGameSummary] = []
    var autoSaveSnapshot: AutoSaveSnapshot? = nil
    var currentSaveID: UUID? = nil
    var hasRecordedCurrentFinishedMatch = false

    // PvP State
    let pvpService = PvPService()
    var pvpRoomId: String? = nil
    var pvpToken: String? = nil
    var pvpRoom: PvPRoomState? = nil
    var pvpError: String? = nil
    var pvpRedTimeMs: Int = 0
    var pvpBlackTimeMs: Int = 0
    var pvpMoveTimeLeftMs: Int? = nil
    var pvpClockAnchorDate: Date? = nil
    var pvpAnchorRedTimeMs: Int = 0
    var pvpAnchorBlackTimeMs: Int = 0
    var pvpAnchorMoveTimeLeftMs: Int? = nil
    var pvpMoveTask: Task<Void, Never>?
    var pvpMoveError: String?
    var pvpClockTask: Task<Void, Never>?
    var pvpCountdownRemainingSec: Int? = nil
    var pvpCountdownDeadline: Date? = nil
    var pvpCountdownTask: Task<Void, Never>? = nil
    var pvpSeenChatIds: Set<String> = []

    var roomSession = UUID()
    var gameSession = UUID()
    var coachRequestID: UUID?
    var pvpSeat: PvPSeat?
    var handledRematchOffers: Set<String> = []
    var rematchRequestID: UUID?
    var pvpRematchError: String?
    var pvpRematchNotice: String?

    var isSendingRematch: Bool { rematchRequestID != nil }

    var canOfferRematch: Bool {
        guard let room = pvpRoom else { return false }
        return mode == .pvp && room.supportsRematch && pvpSeat != nil && pvpToken != nil
            && room.status == "finished" && room.playersJoined == 2 && room.rematchOffer == nil
    }

    var visibleRematchOffer: PvPRematchOffer? {
        guard let room = pvpRoom, room.supportsRematch, pvpSeat != nil, room.status == "finished",
              let offer = room.rematchOffer, offer.gameId == room.gameId,
              !handledRematchOffers.contains(offer.id) else { return nil }
        return offer
    }

    func sentRematchOffer(_ offer: PvPRematchOffer) -> Bool {
        pvpSeat == offer.fromSeat
    }

    @ObservationIgnored var coachPrecomputeTask: Task<Void, Never>?
    @ObservationIgnored var isCoachPrecomputeActive = false
    var aiTask: Task<Void, Never>?
    var aiRequestID: UUID?
    var isLocalBoardFlipped = false

    var isBoardFlipped: Bool {
        if mode == .local {
            return (playerSide == .black) != isLocalBoardFlipped
        }
        return playerSide == .black
    }

    var displayedBoard: [[Piece?]] {
        guard let idx = replayIndex else { return board }
        if idx == 0 { return history.first?.boardBefore ?? board }
        let clamped = min(max(1, idx), history.count)
        return history[clamped - 1].boardAfter
    }

    var displayedLastMove: Move? {
        guard let idx = replayIndex else { return lastMove }
        if idx == 0 { return nil }
        let clamped = min(max(1, idx), history.count)
        return history[clamped - 1].move
    }

    var openingName: String {
        XiangqiEngine.detectOpening(history: history)
    }

    var statusText: String {
        if gameOver {
            if let winner {
                return "\(winner.displayName) thắng! (\(gameOverReason))"
            }
            return "Hòa cờ (\(gameOverReason))"
        }
        if mode == .pvp {
            if pvpRoom == nil || pvpRoom?.status == "waiting" {
                return "Đang chờ đối thủ vào phòng..."
            }
            if pvpRoom?.status == "countdown" {
                let sec = pvpCountdownRemainingSec ?? 5
                return "Trận đấu bắt đầu sau \(sec)s..."
            }
            let isMine = turn == playerSide
            let checkStr = inCheckSide == turn ? " · CHIẾU TƯỚNG!" : ""
            return "Lượt \(turn.displayName) (\(isMine ? "Bạn" : "Đối thủ"))\(checkStr)"
        }
        if mode == .ai {
            if isAIThinking {
                return "Máy (Cấp \(aiLevel)) đang tính nước..."
            }
            let isMine = turn == playerSide
            let checkStr = inCheckSide == turn ? " · CHIẾU!" : ""
            return "Lượt \(turn.displayName) (\(isMine ? "Bạn" : "Máy"))\(checkStr)"
        }
        let checkStr = inCheckSide == turn ? " · CHIẾU TƯỚNG!" : ""
        return "Lượt \(turn.displayName) đi\(checkStr)"
    }

    init() {
        let themeRaw = UserDefaults.standard.string(forKey: "xiangqi_visual_theme") ?? VisualTheme.classic.rawValue
        self.visualTheme = VisualTheme(rawValue: themeRaw) ?? .classic

        let styleRaw = UserDefaults.standard.string(forKey: "xiangqi_piece_style") ?? PieceStyle.calligraphy.rawValue
        self.pieceStyle = PieceStyle(rawValue: styleRaw) ?? .calligraphy

        let soundPref = UserDefaults.standard.object(forKey: "xiangqi_sound_enabled") as? Bool ?? true
        self.isSoundEnabled = soundPref
        let hapticsPref = UserDefaults.standard.object(forKey: "xiangqi_haptics_enabled") as? Bool ?? true
        self.isHapticsEnabled = hapticsPref
        let checkVoiceRaw = UserDefaults.standard.string(forKey: "xiangqi_check_voice") ?? CheckVoice.male.rawValue
        self.checkVoice = CheckVoice(rawValue: checkVoiceRaw) ?? .male

        let lvl = UserDefaults.standard.integer(forKey: "xiangqi_ai_level")
        self.aiLevel = lvl > 0 ? lvl : 5

        let sideRaw = UserDefaults.standard.string(forKey: "xiangqi_side_pref") ?? SidePreference.random.rawValue
        self.sidePreference = SidePreference(rawValue: sideRaw) ?? .random

        self.geminiApiKey = UserDefaults.standard.string(forKey: "xiangqi_gemini_key") ?? ""

        self.winStreak = UserDefaults.standard.integer(forKey: "xiangqi_win_streak")
        self.pvpDisplayName = UserDefaults.standard.string(forKey: "xiangqi_pvp_display_name") ?? ""

        SoundManager.shared.isEnabled = soundPref
        SoundManager.shared.isHapticsEnabled = hapticsPref
        SoundManager.shared.checkVoice = checkVoice
        SoundManager.shared.theme = visualTheme
        loadSavedGames()
    }

    // MARK: - Game Lifecycle
    var openingAnimationID = UUID()
}
