import Foundation

enum XiangqiCoach {
    struct CoachReply: Sendable {
        let text: String
        let highlightMove: Move?
    }

    static func formatNum(_ v: Double) -> String { CoachTactics.formatNum(v) }
    static func formatScore(_ score: Int) -> String { CoachTactics.formatScore(score) }
    static func scoreSummary(_ score: Int, side: Side) -> String { CoachTactics.scoreSummary(score, side: side) }
    static func moveQualityLabel(drop: Int, isExactBest: Bool) -> String { CoachTactics.moveQualityLabel(drop: drop, isExactBest: isExactBest) }
    static func formatPV(_ pv: [Move], startingBoard: [[Piece?]], maxMoves: Int = 8) -> String { CoachTactics.formatPV(pv, startingBoard: startingBoard, maxMoves: maxMoves) }
    static func tacticalObservations(board: [[Piece?]], side: Side) -> [String] { CoachTactics.tacticalObservations(board: board, side: side) }

    private enum CoachIntent: Sendable {
        case suggestMove
        case evaluatePosition
        case reviewLastMove
        case general
    }

    private static func classifyIntent(_ lower: String) -> CoachIntent {
        if lower.contains("gợi ý") || lower.contains("goi y") || lower.contains("đi đâu") || lower.contains("nên đi") {
            return .suggestMove
        }
        if lower.contains("nước vừa") || lower.contains("nuoc vua") || lower.contains("ổn không") || lower.contains("nhận xét") {
            return .reviewLastMove
        }
        if lower.contains("đánh giá") || lower.contains("danh gia") || lower.contains("thế cờ") || lower.contains("ai thắng") || lower.contains("ưu thế") {
            return .evaluatePosition
        }
        return .general
    }

    private enum GeminiRequestError: LocalizedError {
        case httpStatus(model: String, statusCode: Int, message: String)
        case invalidResponse(model: String)
        case noText(model: String)
        case allModelsFailed([String])

        var errorDescription: String? {
            switch self {
            case let .httpStatus(model, statusCode, message):
                return "\(model) trả lỗi HTTP \(statusCode): \(message)"
            case let .invalidResponse(model):
                return "\(model) trả về phản hồi không hợp lệ."
            case let .noText(model):
                return "\(model) không trả về nội dung."
            case let .allModelsFailed(failures):
                return "Không model Gemini nào gọi được. " + failures.joined(separator: " | ")
            }
        }
    }

    private static let geminiModelPriority = [
        "gemini-4-carbon",
        "gemini-4-neon",
        "gemini-4-hydrogen",
        "gemini-3.8-flash",
        "gemini-3.6-flash",
        "gemini-3.5-flash-lite"
    ]

    private static let knowledgeBase: [(keys: [String], answer: String)] = [
        (["pháo đầu", "phao dau", "đương đầu pháo"],
         "**Pháo đầu** (`C2=5` hoặc `C8=5`) là thế khai cuộc tấn công trực diện vào Tốt giữa (Tốt đầu) và uy hiếp thẳng cung Tướng. Điểm mạnh là tạo thế công nhanh, dễ phối hợp Xe và Mã. Cách đỡ phổ biến nhất là **Bình phong mã** hoặc **Thuận pháo**."),
        (["bình phong mã", "binh phong ma"],
         "**Bình phong mã** là nhảy cả 2 Mã lên lộ 3 và lộ 7 (`H2+3` và `H8+7`) để bảo vệ Tốt đầu, kết hợp dâng Tốt 3 hoặc Tốt 7 mở đường. Đây là thế thủ – phản công vững chắc nhất để chống Pháo đầu."),
        (["thuận pháo", "thuan phao", "nghịch pháo", "nghich phao"],
         "**Thuận pháo** là khi Đỏ đi Pháo đầu, Đen cũng đóng Pháo đầu cùng phía (cùng cánh). Đây là thế trận đối công xô xát rất mạnh, bên nào ra Xe nhanh hơn và kiểm soát trục dọc tốt hơn sẽ chiếm ưu. **Nghịch pháo** là đóng Pháo đầu khác phía, biến hóa phức tạp hơn."),
        (["tiên nhân chỉ lộ", "tien nhan chi lo"],
         "**Tiên nhân chỉ lộ** (`P3+1` hoặc `P7+1`) là đẩy Tốt 3 hoặc Tốt 7 lên 1 bước ngay nước đầu. Đây là nước thăm dò cực kỳ linh hoạt: vừa mở đường cho Mã/Pháo, vừa đợi đối phương lộ ý đồ trước khi quyết định công hay thủ."),
        (["phản cung mã", "phan cung ma"],
         "**Phản cung mã** là thế phòng thủ kín kẽ: một Mã lên giữ Tốt đầu, một Pháo bình vào sườn (lộ 4 hoặc 6) nấp sau Mã, Mã còn lại lên tạo thành vòng cung che chở. Rất hợp để rình phản công khi đối phương ham đánh."),
        (["trùng pháo", "trung phao", "pháo lồng", "phao long"],
         "**Trùng pháo (Pháo lồng)** là đòn dùng 2 Pháo đứng thẳng hàng trên cùng một cột hoặc một hàng, Pháo sau dùng Pháo trước làm ngòi để chiếu bí. Nếu đối phương không có quân chèn vào giữa thì cực kỳ nguy hiểm."),
        (["mã hậu pháo", "ma hau phao"],
         "**Mã hậu pháo** là đòn phối hợp kinh điển: Mã đứng sát cung Tướng (khóa đường chạy của Tướng), còn Pháo đứng ngay phía sau Mã làm ngòi chiếu thẳng vào Tướng."),
        (["ngọa tào", "ngoa tao"],
         "**Ngọa tào mã (Mã nằm máng)** là đưa Mã vào điểm sát góc trên cung Tướng đối phương (cột 3 hoặc 7, cách đáy 2 hàng). Nước này vừa chiếu Tướng, vừa chặn đường Tướng chạy vào giữa để Xe/Pháo kết liễu.")
    ]

    static func suggestBestMove(board: [[Piece?]], side: Side, history: [MoveRecord]) -> (move: Move, notation: String, text: String)? {
        guard let analysis = XiangqiAI.shared.analyzeForCoach(board: board, side: side, recentHistory: history) else {
            return nil
        }
        let move = analysis.move
        let notation = XiangqiEngine.toNotation(boardBefore: board, move: move)
        let captured = board[move.toR][move.toC]
        let next = XiangqiEngine.applyMove(board, move: move)
        let givesCheck = XiangqiEngine.isInCheck(next, side: side.opposite)
        let movingPiece = board[move.fromR][move.fromC]
        let pieceName = movingPiece?.vietnameseName ?? "Quân"

        var reasons: [String] = []
        if givesCheck { reasons.append("chiếu Tướng đối phương") }
        if let cap = captured { reasons.append("ăn được quân **\(cap.vietnameseName)**") }
        if analysis.forcedWin { reasons.append("tìm thấy sát cục bắt buộc") }
        let detail = reasons.isEmpty ? "" : " — " + reasons.joined(separator: ", ")

        var lines: [String] = ["Gợi ý tối ưu: **\(notation)** (\(pieceName))\(detail)."]
        lines.append("- Đánh giá: **\(CoachTactics.scoreSummary(analysis.score, side: side))** (độ sâu \(analysis.depth)).")

        let pvText = CoachTactics.formatPV(analysis.pv, startingBoard: board)
        if !pvText.isEmpty && analysis.pv.count > 1 {
            lines.append("- Biến chính dự kiến: `\(pvText)`.")
        }
        if let alt = analysis.alternatives.first, abs(analysis.score - alt.score) <= 80 {
            let altNote = XiangqiEngine.toNotation(boardBefore: board, move: alt.move)
            if altNote != notation {
                lines.append("- Phương án thay thế: **\(altNote)** (\(CoachTactics.scoreSummary(alt.score, side: side))).")
            }
        }
        let tactics = CoachTactics.tacticalObservations(board: board, side: side).prefix(2)
        if !tactics.isEmpty {
            lines.append("- Chiến thuật: \(tactics.joined(separator: "; ")).")
        }
        return (move, notation, lines.joined(separator: "\n"))
    }

    static func evaluatePositionText(board: [[Piece?]], turn: Side, history: [MoveRecord], playerSide: Side) -> String {
        let mat = CoachTactics.evaluateMaterial(board)
        let opening = XiangqiEngine.detectOpening(history: history)
        let inCheckNow = XiangqiEngine.isInCheck(board, side: turn)
        let legalCount = XiangqiEngine.getLegalMoves(board, side: turn).count

        var advText = "Hai bên đang **cân bằng** về lực lượng."
        if mat.diff >= 2 { advText = "**Đỏ** đang hơn lực lượng (+\(CoachTactics.formatNum(mat.diff)) điểm)." }
        else if mat.diff <= -2 { advText = "**Đen** đang hơn lực lượng (+\(CoachTactics.formatNum(abs(mat.diff))) điểm)." }

        let analysis = XiangqiAI.shared.analyzeForCoach(board: board, side: turn, recentHistory: history)
        let engineLine: String
        if let analysis, analysis.depth > 0 {
            let pvText = CoachTactics.formatPV(analysis.pv, startingBoard: board)
            let pvPart = pvText.isEmpty ? "" : " Biến chính: `\(pvText)`."
            engineLine = "\n- Phân tích máy (độ sâu \(analysis.depth)): **\(CoachTactics.scoreSummary(analysis.score, side: turn))**.\(pvPart)"
        } else {
            engineLine = ""
        }

        let tactics = CoachTactics.tacticalObservations(board: board, side: turn).prefix(2)
        let tacticLine = tactics.isEmpty ? "" : "\n- Chiến thuật: \(tactics.joined(separator: "; "))."
        let checkNote = inCheckNow ? "\n⚠️ Bên đang đi (**\(turn.displayName)**) hiện **đang bị chiếu**!" : ""
        let mateNote = legalCount == 0 ? "\n🏁 Ván cờ đã kết thúc (hết nước đi hợp lệ)." : ""

        return """
        **Đánh giá thế cờ hiện tại:**
        - Khai cuộc: **\(opening)**
        - Lực lượng: Đỏ \(CoachTactics.formatNum(mat.red)) – Đen \(CoachTactics.formatNum(mat.black)) (\(advText))
        - Bạn đang cầm **\(playerSide.displayName)**, đã đi tổng cộng **\(history.count) nước**.\(checkNote)\(mateNote)\(engineLine)\(tacticLine)
        """
    }

    static func reviewLastMove(history: [MoveRecord], playerSide: Side) -> String {
        let playerMoves = history.filter { $0.side == playerSide }
        guard let last = playerMoves.last else {
            return "Bạn chưa đi nước nào cả! Hãy đi nước đầu tiên rồi hỏi mình nhận xét nhé."
        }
        let lastIdx = history.lastIndex(of: last) ?? 0
        let previous = Array(history.prefix(lastIdx))
        guard let eval = XiangqiAI.shared.evaluateMoveWithAnalysis(
            boardBefore: last.boardBefore,
            actualMove: last.move,
            playerSide: playerSide,
            recentHistory: previous
        ) else {
            return "Nước **\(last.notation)** là nước hợp lệ."
        }
        if eval.fromBook {
            return "Nước **\(last.notation)** nằm trong sách khai cuộc — hoàn toàn ổn."
        }
        let analysis = eval.bestAnalysis
        let bestNote = XiangqiEngine.toNotation(boardBefore: last.boardBefore, move: analysis.move)
        let isExact = bestNote == last.notation
        let wpBefore = cpToWinProbability(analysis.score)
        let wpAfter = cpToWinProbability(eval.actualScore)
        let category = MoveCategory.classify(winProbBefore: wpBefore, winProbAfter: wpAfter, dropCp: eval.drop, isExactBest: isExact)
        if isExact {
            return "Nước **\(last.notation)** — **\(category.rawValue)**! Trùng khớp với nước máy ưu tiên ở độ sâu \(analysis.depth)."
        }
        let dropText = eval.drop > 15 ? " (tụt \(CoachTactics.formatScore(eval.drop)) điểm)" : ""
        let capBest = last.boardBefore[analysis.move.toR][analysis.move.toC]
        let extra = capBest.map { " (có cơ hội ăn **\($0.vietnameseName)**)" } ?? ""
        let pvText = CoachTactics.formatPV(analysis.pv, startingBoard: last.boardBefore)
        let pvNote = pvText.isEmpty ? "" : "\n- Biến tối ưu: `\(pvText)`."
        let actualPVText = eval.drop >= 160 ? CoachTactics.formatPV(eval.actualPV, startingBoard: last.boardBefore) : ""
        let actualNote = actualPVText.isEmpty ? "" : "\n- Biến thực tế dễ dẫn tới: `\(actualPVText)`."
        return "Nước **\(last.notation)** — **\(category.rawValue)**\(dropText). Ở thế đó bạn nên cân nhắc **\(bestNote)**\(extra).\(pvNote)\(actualNote)"
    }

    static func answerQuestion(
        userText: String,
        board: [[Piece?]],
        turn: Side,
        history: [MoveRecord],
        playerSide: Side,
        gameOver: Bool,
        apiKey: String,
        recentMessages: [ChatMessage] = []
    ) async -> CoachReply {
        let trimmed = userText.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let intent = classifyIntent(lower)

        @Sendable func offlineReply() async -> CoachReply {
            await Task.detached(priority: .userInitiated) {
                localAnswer(lower: lower, board: board, turn: turn, history: history, playerSide: playerSide, gameOver: gameOver)
            }.value
        }

        if !apiKey.isEmpty {
            do {
                return try await askGemini(
                    apiKey: apiKey,
                    userText: trimmed,
                    intent: intent,
                    board: board,
                    turn: turn,
                    history: history,
                    playerSide: playerSide,
                    gameOver: gameOver,
                    recentMessages: recentMessages
                )
            } catch {
                let fallback = await offlineReply()
                return CoachReply(
                    text: "Không gọi được Gemini API (\(error.localizedDescription)). Mình trả lời bằng bộ phân tích tại chỗ nhé:\n\n\(fallback.text)",
                    highlightMove: fallback.highlightMove
                )
            }
        }

        return await offlineReply()
    }

    static func localAnswer(
        lower: String,
        board: [[Piece?]],
        turn: Side,
        history: [MoveRecord],
        playerSide: Side,
        gameOver: Bool
    ) -> CoachReply {
        if lower.contains("gợi ý") || lower.contains("goi y") || lower.contains("đi đâu") || lower.contains("nên đi") {
            if gameOver {
                return CoachReply(text: "Ván cờ đã kết thúc rồi, bấm **Ván mới** để chơi tiếp nhé!", highlightMove: nil)
            }
            if turn != playerSide {
                return CoachReply(text: "Hiện đang là lượt của đối phương, đợi xong lượt mình gợi ý cho bạn nhé.", highlightMove: nil)
            }
            if let sug = suggestBestMove(board: board, side: playerSide, history: history) {
                return CoachReply(text: sug.text, highlightMove: sug.move)
            }
            return CoachReply(text: "Không còn nước đi hợp lệ.", highlightMove: nil)
        }

        if lower.contains("đánh giá") || lower.contains("danh gia") || lower.contains("thế cờ") || lower.contains("ai thắng") || lower.contains("ưu thế") {
            if gameOver { return CoachReply(text: "Ván cờ đã kết thúc. Bạn có thể hỏi mình nhận xét nước vừa rồi.", highlightMove: nil) }
            return CoachReply(text: evaluatePositionText(board: board, turn: turn, history: history, playerSide: playerSide), highlightMove: nil)
        }

        if lower.contains("nước vừa") || lower.contains("nuoc vua") || lower.contains("ổn không") || lower.contains("nhận xét") {
            return CoachReply(text: reviewLastMove(history: history, playerSide: playerSide), highlightMove: nil)
        }

        for item in knowledgeBase {
            if item.keys.contains(where: { lower.contains($0) }) {
                return CoachReply(text: item.answer, highlightMove: nil)
            }
        }

        let opening = XiangqiEngine.detectOpening(history: history)
        return CoachReply(
            text: """
            Thế trận hiện tại đang là **\(opening)** (\(history.count) nước).
            Bạn có thể hỏi mình:
            - *"Gợi ý nước đi"*
            - *"Đánh giá thế cờ"*
            - *"Nước vừa rồi ổn không?"*
            - Hoặc hỏi về *"Pháo đầu"*, *"Bình phong mã"*, *"Thuận pháo"*, *"Mã hậu pháo"*, *"Trùng pháo"*...
            """,
            highlightMove: nil
        )
    }

    static func reactToBadMove(
        actualNotation: String,
        bestNotation: String,
        drop: Int,
        board: [[Piece?]],
        turn: Side,
        history: [MoveRecord],
        playerSide: Side,
        apiKey: String
    ) async -> String {
        let severity = drop >= 850
            ? "nặng (nguy cơ mất Xe hoặc dính sát cục)"
            : (drop >= 380 ? "đáng tiếc (dễ mất Pháo/Mã hoặc hở cánh)" : "hơi hở (mất tiên thủ hoặc mất Tốt)")

        let templates = [
            "Ơ kìa, nước **\(actualNotation)** hơi hở rồi bạn ơi! Lúc nãy mà đi **\(bestNotation)** là mình khó xử hơn nhiều đấy 😅",
            "Ui, bạn đi **\(actualNotation)** thế này là tặng lợi thế cho mình rồi! Ở thế đó **\(bestNotation)** chắc chắn hơn hẳn.",
            "Khoan đã, nước **\(actualNotation)** làm bạn tụt thế rõ rệt (\(severity)). Lần sau gặp thế này thử soi nước **\(bestNotation)** xem sao nhé!",
            "Hehe, cảm ơn nước **\(actualNotation)** nhé! Đùa thôi — thật ra vừa rồi bạn nên đi **\(bestNotation)** để giữ quân và giữ thế."
        ]
        let fallback = templates.randomElement() ?? templates[0]
        guard !apiKey.isEmpty else { return fallback }

        let prompt = "Bạn đang ngồi đánh Cờ Tướng trực tiếp với một người bạn (vai 2 kỳ thủ trò chuyện tự nhiên, thân thiện, hơi trêu nhẹ nhưng hữu ích). Người chơi vừa đi nước tệ là \"\(actualNotation)\" (làm tụt khoảng \(drop / 100) điểm quân, mức \(severity)), trong khi nước tốt hơn là \"\(bestNotation)\". Hãy nhắn 1–2 câu ngắn gọn bằng tiếng Việt (tối đa 40 từ) nhận xét tự nhiên và nhắc khéo nước \"\(bestNotation)\"."
        do {
            return try await askGemini(
                apiKey: apiKey,
                userText: prompt,
                intent: .general,
                board: board,
                turn: turn,
                history: history,
                playerSide: playerSide,
                gameOver: false,
                recentMessages: []
            ).text
        } catch {
            return fallback
        }
    }

    private static func askGemini(
        apiKey: String,
        userText: String,
        intent: CoachIntent,
        board: [[Piece?]],
        turn: Side,
        history: [MoveRecord],
        playerSide: Side,
        gameOver: Bool,
        recentMessages: [ChatMessage]
    ) async throws -> CoachReply {
        let contextLines = recentMessages.suffix(4).map { msg in
            let role = msg.sender == .user ? "Người chơi" : "Cố vấn"
            return "\(role): \(String(msg.text.prefix(160)))"
        }.joined(separator: "\n")
        let historyBlock = contextLines.isEmpty ? "" : "\nHội thoại gần đây:\n\(contextLines)\n"

        let enginePack: (summary: String, tactics: String, highlightMove: Move?) = await Task.detached(priority: .userInitiated) {
            let mat = CoachTactics.evaluateMaterial(board)
            let matText = "Lực lượng Đỏ \(CoachTactics.formatNum(mat.red)) – Đen \(CoachTactics.formatNum(mat.black))"

            if intent == .reviewLastMove, let last = history.last(where: { $0.side == playerSide }) {
                let lastIdx = history.lastIndex(of: last) ?? 0
                let previous = Array(history.prefix(lastIdx))
                let tactics = CoachTactics.tacticalObservations(board: last.boardBefore, side: playerSide)
                let tacticSummary = tactics.isEmpty ? "Không có cảnh báo đặc biệt." : tactics.joined(separator: "; ")

                if let eval = XiangqiAI.shared.evaluateMoveWithAnalysis(
                    boardBefore: last.boardBefore,
                    actualMove: last.move,
                    playerSide: playerSide,
                    recentHistory: previous
                ) {
                    if eval.fromBook {
                        return ("Nước vừa đi (\(last.notation)) nằm trong sách khai cuộc, được xem là ổn | \(matText)", tacticSummary, nil)
                    }
                    let bestNote = XiangqiEngine.toNotation(boardBefore: last.boardBefore, move: eval.bestAnalysis.move)
                    let isExact = bestNote == last.notation
                    let wpBefore = cpToWinProbability(eval.bestAnalysis.score)
                    let wpAfter = cpToWinProbability(eval.actualScore)
                    let category = MoveCategory.classify(winProbBefore: wpBefore, winProbAfter: wpAfter, dropCp: eval.drop, isExactBest: isExact)
                    let bestPV = CoachTactics.formatPV(eval.bestAnalysis.pv, startingBoard: last.boardBefore)
                    let actualPV = CoachTactics.formatPV(eval.actualPV, startingBoard: last.boardBefore)
                    let wpBeforePct = Int((wpBefore * 100).rounded())
                    let wpAfterPct = Int((wpAfter * 100).rounded())
                    let summary = "Đánh giá nước vừa đi (\(last.notation)): \(category.rawValue), tỉ lệ thắng \(wpBeforePct)% → \(wpAfterPct)% (tụt \(CoachTactics.formatScore(eval.drop)) điểm) | Độ sâu \(eval.bestAnalysis.depth) | Nước tối ưu lúc đó: \(bestNote) | Biến tối ưu: \(bestPV) | Biến thực tế: \(actualPV) | \(matText)"
                    return (summary, tacticSummary, nil)
                }
            }

            var summary = "Không có dữ liệu phân tích engine. \(matText)"
            var highlightMove: Move? = nil
            if let analysis = XiangqiAI.shared.analyzeForCoach(board: board, side: turn, recentHistory: history) {
                let bestNote = XiangqiEngine.toNotation(boardBefore: board, move: analysis.move)
                let pvText = CoachTactics.formatPV(analysis.pv, startingBoard: board)
                let altPart: String
                if let alt = analysis.alternatives.first {
                    let altNote = XiangqiEngine.toNotation(boardBefore: board, move: alt.move)
                    let altPV = CoachTactics.formatPV(alt.pv, startingBoard: board, maxMoves: 4)
                    altPart = " | Phương án 2: \(altNote) (\(CoachTactics.scoreSummary(alt.score, side: turn)), PV: \(altPV))"
                } else {
                    altPart = ""
                }
                summary = "Độ sâu \(analysis.depth): \(CoachTactics.scoreSummary(analysis.score, side: turn)) | \(matText) | Nước tối ưu: \(bestNote) | PV: \(pvText)\(altPart)"
                if intent == .suggestMove && !gameOver && turn == playerSide {
                    highlightMove = analysis.move
                }
            }
            let tactics = CoachTactics.tacticalObservations(board: board, side: turn)
            let tacticSummary = tactics.isEmpty ? "Không có cảnh báo đặc biệt." : tactics.joined(separator: "; ")
            return (summary, tacticSummary, highlightMove)
        }.value

        let fen = XiangqiEngine.toFEN(board, turn: turn)
        let opening = XiangqiEngine.detectOpening(history: history)
        let oppSide = playerSide.opposite
        let movesStr = history.enumerated().map { "\($0.offset + 1).[\($0.element.side.displayName)]\($0.element.notation)" }.joined(separator: " ")
        let lastPlayerNote = history.last(where: { $0.side == playerSide })?.notation ?? "(chưa đi)"
        let lastOppNote = history.last(where: { $0.side == oppSide })?.notation ?? "(chưa đi)"

        let prompt = """
        Bạn là HLV Cờ Tướng. Hãy giải thích dựa trên dữ liệu engine chính xác dưới đây, tuyệt đối không bịa nước đi sai luật.
        Người chơi cầm: \(playerSide.displayName).
        Nước gần nhất của người chơi (\(playerSide.displayName)): \(lastPlayerNote).
        Nước gần nhất của đối thủ (\(oppSide.displayName)): \(lastOppNote).
        Lượt hiện tại: \(turn.displayName).
        Khai cuộc: \(opening).
        Biên bản: \(movesStr.isEmpty ? "(chưa đi)" : movesStr).
        FEN: \(fen).
        Phân tích engine: \(enginePack.summary).
        Nhận diện chiến thuật: \(enginePack.tactics).
        \(historyBlock)
        Câu hỏi của người chơi: \(userText)
        """

        var failures: [String] = []
        for model in geminiModelPriority {
            do {
                let text = try await requestGemini(model: model, apiKey: apiKey, prompt: prompt)
                return CoachReply(text: text, highlightMove: enginePack.highlightMove)
            } catch {
                if Task.isCancelled { throw CancellationError() }
                failures.append(error.localizedDescription)
            }
        }
        throw GeminiRequestError.allModelsFailed(failures)
    }

    private static func requestGemini(model: String, apiKey: String, prompt: String) async throws -> String {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions") else {
            throw GeminiRequestError.invalidResponse(model: model)
        }

        var generationConfig: [String: Any] = ["max_output_tokens": 420]
        if model.hasPrefix("gemini-4-") {
            generationConfig["thinking_level"] = "low"
            generationConfig["thinking_summaries"] = "none"
        }

        let body: [String: Any] = [
            "model": model,
            "input": prompt,
            "system_instruction": """
            Bạn là huấn luyện viên Cờ Tướng nói tiếng Việt. Trả lời người chơi tự nhiên, ngắn gọn và dễ hiểu.
            Chỉ đưa ra câu trả lời cuối cùng bằng tiếng Việt; không xuất dàn ý, tiêu đề tiếng Anh, phân tích nội bộ, hay văn bản hướng dẫn cho chính bạn.
            """,
            "generation_config": generationConfig,
            "store": false
        ]
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw GeminiRequestError.invalidResponse(model: model)
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw GeminiRequestError.httpStatus(
                model: model,
                statusCode: httpResponse.statusCode,
                message: apiErrorMessage(from: data)
            )
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GeminiRequestError.invalidResponse(model: model)
        }

        let directText = (json["output_text"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let steps = json["steps"] as? [[String: Any]] ?? []
        let finalOutput = steps.last { $0["type"] as? String == "model_output" }
        let stepText = (finalOutput?["content"] as? [[String: Any]] ?? [])
            .filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let text = directText.flatMap { $0.isEmpty ? nil : $0 } ?? stepText
        guard !text.isEmpty else {
            throw GeminiRequestError.noText(model: model)
        }
        return text
    }

    private static func apiErrorMessage(from data: Data) -> String {
        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let error = json["error"] as? [String: Any],
            let message = error["message"] as? String
        else {
            return "Máy chủ không cung cấp chi tiết lỗi."
        }
        return String(message.prefix(180))
    }

}
