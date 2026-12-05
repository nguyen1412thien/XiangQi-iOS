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

    // MARK: - Game State
    private var pendingMoveAudio: MoveRecord?
    private var pendingReplayAudio: MoveRecord?
    private var pendingUndoAudio: MoveRecord?
    private var preplayedCheckAudioID: UUID?
    var moveAudioID: UUID? {
        replayIndex == nil ? pendingMoveAudio?.id : pendingReplayAudio?.id
    }
    var moveIsCheck: Bool {
        replayIndex == nil ? (pendingMoveAudio?.isCheck ?? (inCheckSide != nil))
            : (pendingReplayAudio?.isCheck ?? false)
    }
    var undoMove: Move? { replayIndex == nil ? pendingUndoAudio?.move : nil }
    var undoMoveAudioID: UUID? { replayIndex == nil ? pendingUndoAudio?.id : nil }

    var mode: GameMode = .ai
    var board: [[Piece?]] = XiangqiEngine.createInitialBoard()
    var turn: Side = .red
    var playerSide: Side = .red
    var history: [MoveRecord] = []
    var gameOver: Bool = false
    var winner: Side? = nil
    var gameOverReason: String = ""
    var isAIThinking: Bool = false
    var canUndoMove: Bool { mode != .pvp && !history.isEmpty }
    private var winStreakBeforeGameOver: Int?

    // Selection & Highlights
    var selectedSquare: BoardSquare? = nil
    var legalMovesForSelected: [Move] = []
    var lastMove: Move? = nil
    var coachHighlightMove: Move? = nil
    var inCheckSide: Side? = nil

    // Replay State (nil = live)
    var replayIndex: Int? = nil
    var isAutoReplaying: Bool = false
    private var autoReplayTask: Task<Void, Never>?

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
    private(set) var pendingPvpChat: ChatMessage?

    // Saved Games
    var savedGames: [SavedGame] = []

    // PvP State
    let pvpService = PvPService()
    var pvpRoomId: String? = nil
    var pvpToken: String? = nil
    var pvpRoom: PvPRoomState? = nil
    var pvpError: String? = nil
    var pvpRedTimeMs: Int = 0
    var pvpBlackTimeMs: Int = 0
    var pvpMoveTimeLeftMs: Int? = nil
    private var pvpMoveTask: Task<Void, Never>?
    var pvpMoveError: String?
    private var pvpClockTask: Task<Void, Never>?
    private var pvpSeenChatIds: Set<String> = []

    private var roomSession = UUID()
    private var gameSession = UUID()
    private var coachRequestID: UUID?
    private var pvpSeat: PvPSeat?
    private var handledRematchOffers: Set<String> = []
    private var rematchRequestID: UUID?
    var pvpRematchError: String?
    private(set) var pvpRematchNotice: String?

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

    private var aiTask: Task<Void, Never>?

    var isBoardFlipped: Bool {
        playerSide == .black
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
            if pvpRoom?.status == "waiting" {
                return "Phòng \(pvpRoomId ?? "") · Đang chờ đối thủ..."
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

        SoundManager.shared.isEnabled = soundPref
        SoundManager.shared.isHapticsEnabled = hapticsPref
        SoundManager.shared.checkVoice = checkVoice
        SoundManager.shared.theme = visualTheme
        loadSavedGames()
    }

    // MARK: - Game Lifecycle
    private(set) var openingAnimationID = UUID()

    func startNewGame(mode: GameMode? = nil, preferredSide: Side? = nil) {
        aiTask?.cancel()
        stopAutoReplay()
        if let newMode = mode {
            if self.mode == .pvp && newMode != .pvp {
                leavePvpRoom()
            }
            self.mode = newMode
        }

        if self.mode != .pvp { gameSession = UUID() }
        winStreakBeforeGameOver = nil
        isCoachTyping = false

        board = XiangqiEngine.createInitialBoard()
        turn = .red
        history = []
        pendingMoveAudio = nil
        pendingReplayAudio = nil
        pendingUndoAudio = nil
        preplayedCheckAudioID = nil
        gameOver = false
        winner = nil
        gameOverReason = ""
        isAIThinking = false
        selectedSquare = nil
        legalMovesForSelected = []
        lastMove = nil
        coachHighlightMove = nil
        inCheckSide = nil
        replayIndex = nil

        if self.mode != .pvp {
            openingAnimationID = UUID()
            SoundManager.shared.playGameStart()
        }

        if self.mode == .ai {
            if let preferredSide {
                playerSide = preferredSide
            } else {
                switch sidePreference {
                case .random: playerSide = Bool.random() ? .red : .black
                case .red: playerSide = .red
                case .black: playerSide = .black
                }
            }
            if turn != playerSide {
                triggerAIMove()
            }
        } else if self.mode == .local {
            playerSide = preferredSide ?? .red
        }
    }

    func canHumanInteract() -> Bool {
        guard replayIndex == nil, !gameOver else { return false }
        switch mode {
        case .ai: return !isAIThinking && turn == playerSide
        case .local: return true
        case .pvp:
            guard let room = pvpRoom, room.status == "playing", pvpMoveTask == nil else { return false }
            return turn == playerSide
        }
    }

    func handleSquareTap(r: Int, c: Int) {
        guard canHumanInteract() else { return }

        if let sel = selectedSquare {
            if sel.r == r && sel.c == c {
                selectedSquare = nil
                legalMovesForSelected = []
                return
            }
            if let move = legalMovesForSelected.first(where: { $0.toR == r && $0.toC == c }) {
                executeMove(move, isRemoteOrAI: false)
                return
            }
        }

        if let piece = board[r][c], piece.side == turn {
            selectedSquare = BoardSquare(r: r, c: c)
            legalMovesForSelected = XiangqiEngine.getLegalMovesForSquare(board, r: r, c: c)
            SoundManager.shared.playSelect()
        } else {
            if selectedSquare != nil { SoundManager.shared.playInvalidMove() }
            selectedSquare = nil
            legalMovesForSelected = []
        }
    }

    func executeMove(_ move: Move, isRemoteOrAI: Bool) {
        pendingReplayAudio = nil
        pendingUndoAudio = nil
        let boardBefore = board
        let movingSide = turn
        let captured = boardBefore[move.toR][move.toC]
        let notation = XiangqiEngine.toNotation(boardBefore: boardBefore, move: move)
        if mode == .pvp {
            submitPvpMove(move, notation: notation)
            return
        }
        let nextBoard = XiangqiEngine.applyMove(boardBefore, move: move)
        let oppSide = movingSide.opposite
        let oppInCheck = XiangqiEngine.isInCheck(nextBoard, side: oppSide)

        board = nextBoard
        turn = oppSide
        lastMove = move
        selectedSquare = nil
        legalMovesForSelected = []
        coachHighlightMove = nil
        inCheckSide = oppInCheck ? oppSide : nil

        let record = MoveRecord(
            move: move,
            side: movingSide,
            notation: notation,
            captured: captured,
            boardBefore: boardBefore,
            boardAfter: nextBoard,
            isCheck: oppInCheck
        )
        history.append(record)

        pendingMoveAudio = record
        preplayedCheckAudioID = nil

        // Check mate / stalemate
        if !XiangqiEngine.hasLegalMove(nextBoard, side: oppSide) {
            finishGame(winner: movingSide, reason: oppInCheck ? "Chiếu bí" : "Hết nước đi")
        } else if let repetition = XiangqiEngine.repetitionOutcome(history: history) {
            switch repetition {
            case .perpetualOffender(let offender):
                finishGame(winner: offender.opposite, reason: "Lặp chiếu/đuổi liên tục")
            case .draw:
                finishGame(winner: nil, reason: "Hòa do lặp thế cờ")
            }
        }

        if mode == .ai && !gameOver && !isRemoteOrAI {
            // Evaluate move quality for coach reaction in background
            let session = gameSession
            let prevNotes = history.dropLast().map(\.notation)
            let apiKey = geminiApiKey
            let pSide = playerSide
            let histSnap = history
            let turnSnap = turn
            let boardSnap = board

            Task.detached(priority: .utility) {
                let eval = XiangqiAI.shared.evaluateMoveQuality(
                    boardBefore: boardBefore,
                    actualMove: move,
                    playerSide: movingSide,
                    historyNotations: prevNotes
                )
                if eval.drop >= 240, let best = eval.bestMove {
                    let bestNote = XiangqiEngine.toNotation(boardBefore: boardBefore, move: best)
                    if bestNote != notation {
                        let reaction = await XiangqiCoach.reactToBadMove(
                            actualNotation: notation,
                            bestNotation: bestNote,
                            drop: eval.drop,
                            board: boardSnap,
                            turn: turnSnap,
                            history: histSnap,
                            playerSide: pSide,
                            apiKey: apiKey
                        )
                        await MainActor.run {
                            guard self.mode == .ai, self.gameSession == session else { return }
                            self.appendChat(sender: .coach, text: reaction)
                        }
                    }
                }
            }

            if turn != playerSide {
                triggerAIMove()
            }
        }
    }

    private func triggerAIMove() {
        isAIThinking = true
        let boardSnap = board
        let aiSide = playerSide.opposite
        let level = aiLevel
        let notes = history.map(\.notation)
        let recentHistory = Array(history.suffix(12))

        aiTask?.cancel()
        aiTask = Task.detached(priority: .userInitiated) {
            let moveStart = ContinuousClock.now
            // Yield briefly so the player's move animation frame starts immediately
            try? await Task.sleep(for: .milliseconds(50))
            if Task.isCancelled { return }
            let move = XiangqiAI.shared.chooseBestMove(
                board: boardSnap,
                aiSide: aiSide,
                level: level,
                historyNotations: notes,
                recentHistory: recentHistory
            )
            // Wait for the player's move flight + landing animation to finish before applying AI's move
            let elapsed = moveStart.duration(to: .now)
            let minDelay = Duration.milliseconds(560)
            if elapsed < minDelay {
                try? await Task.sleep(for: minDelay - elapsed)
            }
            await MainActor.run {
                guard !Task.isCancelled, self.mode == .ai, !self.gameOver else { return }
                self.isAIThinking = false
                if let move {
                    self.executeMove(move, isRemoteOrAI: true)
                }
            }
        }
    }

    func resignGame() {
        guard !gameOver else { return }
        if mode == .pvp {
            guard let room = pvpRoom, let token = pvpToken else { return }
            let session = gameSession
            Task {
                do {
                    let updated = try await pvpService.resign(roomId: room.roomId, token: token, gameId: room.gameId)
                    guard gameSession == session else { return }
                    applyPvpRoomState(updated)
                } catch {
                    guard gameSession == session else { return }
                    pvpMoveError = error.localizedDescription
                    await refreshPvpRoom()
                }
            }
            return
        }
        let loseSide = (mode == .local) ? turn : playerSide
        finishGame(winner: loseSide.opposite, reason: "Đầu hàng")
    }

    func playCheckAudio(id: UUID) {
        if replayIndex != nil {
            guard let record = pendingReplayAudio, record.id == id,
                  record.isCheck, record.boardAfter == displayedBoard,
                  preplayedCheckAudioID != id else { return }
            preplayedCheckAudioID = id
            SoundManager.shared.playCheck()
            return
        }
        guard let record = pendingMoveAudio, record.id == id, record.isCheck,
              record.boardAfter == board,
              preplayedCheckAudioID != id else { return }
        preplayedCheckAudioID = id
        SoundManager.shared.playCheck()
    }

    func playMoveAudio(id: UUID) {
        if replayIndex != nil {
            guard let record = pendingReplayAudio, record.id == id,
                  record.boardAfter == displayedBoard else { return }
            let checkWasPreplayed = preplayedCheckAudioID == id
            pendingReplayAudio = nil
            preplayedCheckAudioID = nil
            if record.isCheck && !checkWasPreplayed { SoundManager.shared.playCheck() }
            if record.captured != nil {
                SoundManager.shared.playCapture(isCheck: record.isCheck)
            } else {
                SoundManager.shared.playMove(isCheck: record.isCheck)
            }
            return
        }
        guard let record = pendingMoveAudio, record.id == id,
              record.boardAfter == board else { return }
        let checkWasPreplayed = preplayedCheckAudioID == id
        pendingMoveAudio = nil
        preplayedCheckAudioID = nil

        if record.isCheck {
            if !checkWasPreplayed { SoundManager.shared.playCheck() }
            if record.captured != nil {
                SoundManager.shared.playCapture(isCheck: true)
            } else {
                SoundManager.shared.playMove(isCheck: true)
            }
        } else if record.captured != nil {
            SoundManager.shared.playCapture()
        } else {
            SoundManager.shared.playMove()
        }

        if gameOver {
            SoundManager.shared.playGameOver(win: winner.map { $0 == playerSide })
        }
    }

    private func finishGame(winner: Side?, reason: String) {
        gameOver = true
        self.winner = winner
        gameOverReason = reason
        isAIThinking = false

        let didWin = (winner == playerSide)
        if moveAudioID == nil || pendingMoveAudio?.boardAfter != board {
            SoundManager.shared.playGameOver(win: winner.map { $0 == playerSide })
        }

        if mode == .ai, let winner {
            if winStreakBeforeGameOver == nil {
                winStreakBeforeGameOver = winStreak
            }
            if winner == playerSide {
                winStreak += 1
            } else {
                winStreak = 0
            }
        }
    }

    // MARK: - Replay
    func undoLastMove() {
        guard canUndoMove, let record = history.popLast() else { return }

        aiTask?.cancel()
        aiTask = nil
        gameSession = UUID()
        stopAutoReplay()
        replayIndex = nil
        pendingMoveAudio = nil
        pendingReplayAudio = nil
        preplayedCheckAudioID = nil
        if gameOver, mode == .ai, let winStreakBeforeGameOver {
            winStreak = winStreakBeforeGameOver
            self.winStreakBeforeGameOver = nil
        }

        board = record.boardBefore
        turn = record.side
        lastMove = history.last?.move
        pendingUndoAudio = record
        isCoachTyping = false
        selectedSquare = nil
        legalMovesForSelected = []
        coachHighlightMove = nil
        inCheckSide = XiangqiEngine.isInCheck(board, side: turn) ? turn : nil
        gameOver = false
        winner = nil
        gameOverReason = ""
        isAIThinking = false
    }

    func playUndoMoveAudio(id: UUID) {
        guard let record = pendingUndoAudio, record.id == id,
              replayIndex == nil, record.boardBefore == board else { return }
        pendingUndoAudio = nil
        SoundManager.shared.playMove()
    }

    func jumpToReplay(_ idx: Int?) {
        let previousIndex = replayIndex
        stopAutoReplay()
        pendingReplayAudio = nil
        pendingUndoAudio = nil
        preplayedCheckAudioID = nil
        if idx != nil {
            pendingMoveAudio = nil
        }
        guard !history.isEmpty else {
            replayIndex = nil
            return
        }
        if let idx {
            let nextIndex = min(max(0, idx), history.count)
            if let previousIndex, nextIndex == previousIndex + 1, nextIndex > 0 {
                pendingReplayAudio = history[nextIndex - 1]
            }
            replayIndex = nextIndex
        } else {
            replayIndex = nil
        }
    }

    func toggleAutoReplay() {
        if isAutoReplaying {
            stopAutoReplay()
            return
        }
        guard !history.isEmpty else { return }
        isAutoReplaying = true
        pendingMoveAudio = nil
        pendingReplayAudio = nil
        pendingUndoAudio = nil
        preplayedCheckAudioID = nil
        if replayIndex == nil || replayIndex == history.count {
            replayIndex = 0
        }
        autoReplayTask = Task {
            while !Task.isCancelled && isAutoReplaying {
                try? await Task.sleep(for: .milliseconds(850))
                if Task.isCancelled { break }
                let cur = replayIndex ?? 0
                let nextIndex = min(cur + 1, history.count)
                if nextIndex == cur + 1 {
                    pendingReplayAudio = history[cur]
                    preplayedCheckAudioID = nil
                }
                replayIndex = nextIndex
                if replayIndex == history.count {
                    stopAutoReplay()
                    break
                }
            }
        }
    }

    func stopAutoReplay() {
        isAutoReplaying = false
        autoReplayTask?.cancel()
        autoReplayTask = nil
    }

    // MARK: - Coach & Chat
    func appendChat(sender: ChatMessage.Sender, text: String, suggestedMove: Move? = nil) {
        chatMessages.append(ChatMessage(sender: sender, text: text, suggestedMove: suggestedMove))
        if sender != .user && !isChatOpen {
            unreadChatCount += 1
        }
    }

    func sendPrivateCoachPrompt(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard mode == .pvp, !trimmed.isEmpty, !isCoachTyping else { return }

        let session = gameSession
        let roomSession = self.roomSession
        let requestID = UUID()
        coachRequestID = requestID
        appendChat(sender: .user, text: trimmed)
        isCoachTyping = true
        coachHighlightMove = nil

        let boardSnap = board
        let turnSnap = turn
        let histSnap = history
        let pSide = playerSide
        let isOver = gameOver
        let key = geminiApiKey
        let lower = trimmed.lowercased()
        let isMoveSuggestion = lower.contains("gợi ý") || lower.contains("goi y")
            || lower.contains("đi đâu") || lower.contains("nên đi")
        let localReplyTask = key.isEmpty || !isMoveSuggestion ? nil : Task.detached(priority: .userInitiated) {
            XiangqiCoach.localAnswer(
                lower: lower,
                board: boardSnap,
                turn: turnSnap,
                history: histSnap,
                playerSide: pSide,
                gameOver: isOver
            )
        }

        Task {
            let reply: XiangqiCoach.CoachReply
            if let localReplyTask {
                let geminiReply = await XiangqiCoach.answerQuestion(
                    userText: trimmed,
                    board: boardSnap,
                    turn: turnSnap,
                    history: histSnap,
                    playerSide: pSide,
                    gameOver: isOver,
                    apiKey: key
                )
                let localReply = await localReplyTask.value
                if geminiReply.highlightMove == nil, let suggestedMove = localReply.highlightMove {
                    reply = XiangqiCoach.CoachReply(text: localReply.text, highlightMove: suggestedMove)
                } else {
                    reply = geminiReply
                }
            } else {
                reply = await XiangqiCoach.answerQuestion(
                    userText: trimmed,
                    board: boardSnap,
                    turn: turnSnap,
                    history: histSnap,
                    playerSide: pSide,
                    gameOver: isOver,
                    apiKey: key
                )
            }

            guard self.mode == .pvp, self.gameSession == session, self.roomSession == roomSession,
                  self.coachRequestID == requestID else { return }
            self.coachRequestID = nil
            self.isCoachTyping = false

            let positionUnchanged = self.board == boardSnap && self.turn == turnSnap
                && self.history == histSnap && self.gameOver == isOver
            let currentSuggestion = positionUnchanged ? reply.highlightMove : nil
            self.coachHighlightMove = currentSuggestion
            self.appendChat(sender: .coach, text: reply.text, suggestedMove: currentSuggestion)
        }
    }

    func sendChatMessage(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if mode == .pvp {
            guard let rid = pvpRoomId, let token = pvpToken, pendingPvpChat == nil else { return }
            let text = String(trimmed.unicodeScalars.prefix(400)).trimmingCharacters(in: .whitespacesAndNewlines)
            let message = ChatMessage(sender: .user, text: text)
            pendingPvpChat = message
            pvpChatError = nil
            chatMessages.append(message)
            let session = gameSession
            Task {
                do {
                    let room = try await pvpService.sendChat(roomId: rid, token: token, text: message.text)
                    guard gameSession == session else { return }
                    applyPvpRoomState(room)
                    if pendingPvpChat?.id == message.id {
                        pendingPvpChat = nil
                        chatMessages.removeAll { $0.id == message.id }
                        pvpChatError = "Máy chủ chưa xác nhận tin nhắn."
                    }
                } catch {
                    guard gameSession == session, pendingPvpChat?.id == message.id else { return }
                    pendingPvpChat = nil
                    chatMessages.removeAll { $0.id == message.id }
                    pvpChatError = error.localizedDescription
                }
            }
            return
        }

        guard mode == .ai, !isCoachTyping else { return }
        let session = gameSession
        appendChat(sender: .user, text: trimmed)
        isCoachTyping = true
        let boardSnap = board
        let turnSnap = turn
        let histSnap = history
        let pSide = playerSide
        let isOver = gameOver
        let key = geminiApiKey

        Task {
            let reply = await XiangqiCoach.answerQuestion(
                userText: trimmed,
                board: boardSnap,
                turn: turnSnap,
                history: histSnap,
                playerSide: pSide,
                gameOver: isOver,
                apiKey: key
            )
            guard self.mode == .ai, self.gameSession == session else { return }
            self.isCoachTyping = false
            let currentSuggestion = self.board == boardSnap && self.turn == turnSnap && !self.gameOver
                ? reply.highlightMove : nil
            self.coachHighlightMove = currentSuggestion
            self.appendChat(sender: .coach, text: reply.text, suggestedMove: currentSuggestion)
        }
    }

    // MARK: - Saves
    private var savesFileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("xiangqi_saves.json")
    }

    func loadSavedGames() {
        guard let data = try? Data(contentsOf: savesFileURL),
              let decoded = try? JSONDecoder().decode([SavedGame].self, from: data) else {
            savedGames = []
            return
        }
        savedGames = decoded.sorted { $0.date > $1.date }
    }

    func saveCurrentGame(name: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM HH:mm"
        let finalName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Ván \(formatter.string(from: Date()))"
            : name.trimmingCharacters(in: .whitespacesAndNewlines)

        let save = SavedGame(
            id: UUID(),
            name: finalName,
            date: Date(),
            mode: mode == .pvp ? .local : mode,
            aiLevel: aiLevel,
            playerSide: playerSide,
            turn: turn,
            board: board,
            history: history
        )
        savedGames.insert(save, at: 0)
        persistSaves()
    }

    func loadGame(_ save: SavedGame) {
        pendingMoveAudio = nil
        pendingUndoAudio = nil
        preplayedCheckAudioID = nil
        winStreakBeforeGameOver = nil
        aiTask?.cancel()
        stopAutoReplay()
        if mode == .pvp {
            leavePvpRoom()
        }
        gameSession = UUID()
        isCoachTyping = false
        coachHighlightMove = nil
        mode = save.mode
        aiLevel = save.aiLevel
        playerSide = save.playerSide
        turn = save.turn
        board = save.board
        history = save.history.map { item in
            MoveRecord(
                id: item.id,
                move: item.move,
                side: item.side,
                notation: XiangqiEngine.toNotation(boardBefore: item.boardBefore, move: item.move),
                captured: item.captured,
                boardBefore: item.boardBefore,
                boardAfter: item.boardAfter,
                isCheck: item.isCheck
            )
        }
        lastMove = save.history.last?.move
        inCheckSide = XiangqiEngine.isInCheck(board, side: turn) ? turn : nil
        gameOver = XiangqiEngine.getLegalMoves(board, side: turn).isEmpty
        winner = gameOver ? turn.opposite : nil
        gameOverReason = gameOver ? (inCheckSide == nil ? "Hết nước đi" : "Chiếu bí") : ""
        if !gameOver, let repetition = XiangqiEngine.repetitionOutcome(history: history) {
            switch repetition {
            case .perpetualOffender(let offender):
                finishGame(winner: offender.opposite, reason: "Lặp chiếu/đuổi liên tục")
            case .draw:
                finishGame(winner: nil, reason: "Hòa do lặp thế cờ")
            }
        }
        replayIndex = nil
        selectedSquare = nil
        legalMovesForSelected = []
        coachHighlightMove = nil
        isAIThinking = false

        if mode == .ai && !gameOver && turn != playerSide {
            triggerAIMove()
        }
    }

    func deleteSave(_ save: SavedGame) {
        savedGames.removeAll { $0.id == save.id }
        persistSaves()
    }

    private func persistSaves() {
        if let data = try? JSONEncoder().encode(savedGames) {
            try? data.write(to: savesFileURL)
        }
    }

    // MARK: - PvP Room Handling
    private func submitPvpMove(_ move: Move, notation: String) {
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

    private func resetPvpMoveRequest() {
        pvpMoveTask?.cancel()
        pvpMoveTask = nil
        pvpMoveError = nil
    }

    func createPvpRoom(hostSide: SidePreference, gameTimeSec: String, moveTimeoutSec: String) async {
        pvpError = nil
        let session = roomSession
        do {
            let response = try await pvpService.createRoom(hostSide: hostSide, gameTimeSec: gameTimeSec,
                                                          moveTimeoutSec: moveTimeoutSec)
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
            let response = try await pvpService.joinRoom(roomId: rid, savedToken: savedToken)
            guard !Task.isCancelled, roomSession == session else { return false }
            if enterPvpRoom(response, isHost: false) { return true }
            pvpError = response.error ?? "Không thể vào phòng."
        } catch {
            guard !Task.isCancelled, roomSession == session else { return false }
            pvpError = "Lỗi kết nối server: \(error.localizedDescription)"
        }
        return false
    }

    private func enterPvpRoom(_ response: PvPCreateResponse, isHost: Bool) -> Bool {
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

    private func connectPvpRoom() {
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

    private func refreshPvpRoom() async {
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

    private func resetPvpGameRequests() {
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

    private func sendRematch(_ action: PvPRematchAction) {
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
                appendChat(sender: fromMe ? .user : message.side == "sys" ? .system : .opponent, text: message.text)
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
                jumpToReplay(history.isEmpty ? nil : history.count)
            }
            lastMove = rebuiltHistory.last?.move
            inCheckSide = XiangqiEngine.isInCheck(board, side: turn) ? turn : nil
            if !gameChanged, !legacyRestart, rebuiltHistory.count > previousHistory.count, let last = rebuiltHistory.last {
                pendingMoveAudio = replayIndex == nil ? last : nil
                preplayedCheckAudioID = nil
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

    private func startPvpClockTickerIfNeeded() {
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
