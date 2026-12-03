import Foundation

enum XiangqiCoach {
    struct CoachReply: Sendable {
        let text: String
        let highlightMove: Move?
    }

    private static let knowledgeBase: [(keys: [String], answer: String)] = [
        (["pháo đầu", "phao dau", "đương đầu pháo"],
         "**Pháo đầu** (`P2-5` hoặc `P8-5`) là thế khai cuộc tấn công trực diện vào Tốt giữa (Tốt đầu) và uy hiếp thẳng cung Tướng. Điểm mạnh là tạo thế công nhanh, dễ phối hợp Xe lộ 1/9 và Mã. Cách đỡ phổ biến nhất là **Bình phong mã** hoặc **Thuận pháo**."),
        (["bình phong mã", "binh phong ma"],
         "**Bình phong mã** là nhảy cả 2 Mã lên lộ 3 và lộ 7 (`M2.3` và `M8.7`) để bảo vệ Tốt đầu, kết hợp dâng Tốt 3 hoặc Tốt 7 mở đường. Đây là thế thủ – phản công vững chắc nhất để chống Pháo đầu."),
        (["thuận pháo", "thuan phao", "nghịch pháo", "nghich phao"],
         "**Thuận pháo** là khi Đỏ đi Pháo đầu, Đen cũng đóng Pháo đầu cùng phía (cùng cánh). Đây là thế trận đối công xô xát rất mạnh, bên nào ra Xe nhanh hơn và kiểm soát trục dọc tốt hơn sẽ chiếm ưu. **Nghịch pháo** là đóng Pháo đầu khác phía, biến hóa phức tạp hơn."),
        (["tiên nhân chỉ lộ", "tien nhan chi lo"],
         "**Tiên nhân chỉ lộ** (`B3.1` hoặc `B7.1`) là đẩy Tốt 3 hoặc Tốt 7 lên 1 bước ngay nước đầu. Đây là nước thăm dò cực kỳ linh hoạt: vừa mở đường cho Mã/Pháo, vừa đợi đối phương lộ ý đồ trước khi quyết định công hay thủ."),
        (["phản cung mã", "phan cung ma"],
         "**Phản cung mã** là thế phòng thủ kín kẽ: một Mã lên giữ Tốt đầu, một Pháo bình vào sườn (lộ 4 hoặc 6) nấp sau Mã, Mã còn lại lên tạo thành vòng cung che chở. Rất hợp để rình phản công khi đối phương ham đánh."),
        (["trùng pháo", "trung phao", "pháo lồng", "phao long"],
         "**Trùng pháo (Pháo lồng)** là đòn dùng 2 Pháo đứng thẳng hàng trên cùng một cột hoặc một hàng, Pháo sau dùng Pháo trước làm ngòi để chiếu bí. Nếu đối phương không có quân chèn vào giữa thì cực kỳ nguy hiểm."),
        (["mã hậu pháo", "ma hau phao"],
         "**Mã hậu pháo** là đòn phối hợp kinh điển: Mã đứng sát cung Tướng (khóa đường chạy của Tướng), còn Pháo đứng ngay phía sau Mã làm ngòi chiếu thẳng vào Tướng."),
        (["ngọa tào", "ngoa tao"],
         "**Ngọa tào mã (Mã nằm máng)** là đưa Mã vào điểm sát góc trên cung Tướng đối phương (cột 3 hoặc 7, cách đáy 2 hàng). Nước này vừa chiếu Tướng, vừa chặn đường Tướng chạy vào giữa để Xe/Pháo kết liễu.")
    ]

    static func evaluateMaterial(_ board: [[Piece?]]) -> (red: Double, black: Double, diff: Double) {
        var red = 0.0
        var black = 0.0
        for r in 0..<10 {
            for c in 0..<9 {
                guard let p = board[r][c], p.type != .king else { continue }
                if p.side == .red { red += p.materialValue }
                else { black += p.materialValue }
            }
        }
        return (red, black, (red - black).rounded(toPlaces: 1))
    }

    static func suggestBestMove(board: [[Piece?]], side: Side, historyNotations: [String]) -> (move: Move, notation: String, text: String)? {
        guard let move = XiangqiAI.shared.chooseBestMove(board: board, aiSide: side, level: 4, historyNotations: historyNotations) else {
            return nil
        }
        let notation = XiangqiEngine.toNotation(boardBefore: board, move: move)
        let captured = board[move.toR][move.toC]
        let next = XiangqiEngine.applyMove(board, move: move)
        let givesCheck = XiangqiEngine.isInCheck(next, side: side.opposite)
        let movingPiece = board[move.fromR][move.fromC]
        let pieceName = movingPiece?.vietnameseName ?? "Quân"

        var reasons: [String] = []
        if givesCheck { reasons.append("chiếu Tướng đối phương") }
        if let cap = captured { reasons.append("ăn được quân **\(cap.vietnameseName)**") }
        if !givesCheck && captured == nil {
            switch movingPiece?.type {
            case .rook: reasons.append("đưa Xe ra trục thoáng kiểm soát bàn cờ")
            case .horse: reasons.append("phát triển Mã lên vị trí đẹp")
            case .cannon: reasons.append("điều Pháo vào vị trí gây áp lực")
            default: reasons.append("củng cố thế trận và mở đường cho quân chủ lực")
            }
        }

        return (move, notation, "Gợi ý cho bạn: đi **\(notation)** (\(pieceName)) — giúp \(reasons.joined(separator: ", ")).")
    }

    static func evaluatePositionText(board: [[Piece?]], turn: Side, history: [MoveRecord], playerSide: Side) -> String {
        let mat = evaluateMaterial(board)
        let opening = XiangqiEngine.detectOpening(history: history)
        let inCheckNow = XiangqiEngine.isInCheck(board, side: turn)
        let legalCount = XiangqiEngine.getLegalMoves(board, side: turn).count

        var advText = "Hai bên đang **cân bằng** về lực lượng."
        if mat.diff >= 2 { advText = "**Đỏ** đang hơn lực lượng (+\(formatNum(mat.diff)) điểm)." }
        else if mat.diff <= -2 { advText = "**Đen** đang hơn lực lượng (+\(formatNum(abs(mat.diff))) điểm)." }

        let checkNote = inCheckNow ? "\n⚠️ Bên đang đi (**\(turn.displayName)**) hiện **đang bị chiếu**!" : ""
        let mateNote = legalCount == 0 ? "\n🏁 Ván cờ đã kết thúc (hết nước đi hợp lệ)." : ""

        return """
        **Đánh giá thế cờ hiện tại:**
        - Khai cuộc: **\(opening)**
        - Lực lượng: Đỏ \(formatNum(mat.red)) – Đen \(formatNum(mat.black)) (\(advText))
        - Bạn đang cầm **\(playerSide.displayName)**, đã đi tổng cộng **\(history.count) nước**.\(checkNote)\(mateNote)
        """
    }

    static func reviewLastMove(history: [MoveRecord], playerSide: Side) -> String {
        let playerMoves = history.filter { $0.side == playerSide }
        guard let last = playerMoves.last else {
            return "Bạn chưa đi nước nào cả! Hãy đi nước đầu tiên rồi hỏi mình nhận xét nhé."
        }
        let lastIdx = history.lastIndex(of: last) ?? 0
        let prevNotes = history.prefix(lastIdx).map(\.notation)
        guard let best = XiangqiAI.shared.chooseBestMove(board: last.boardBefore, aiSide: playerSide, level: 4, historyNotations: Array(prevNotes)) else {
            return "Nước **\(last.notation)** là nước hợp lệ."
        }
        let bestNote = XiangqiEngine.toNotation(boardBefore: last.boardBefore, move: best)
        if bestNote == last.notation {
            return "Nước **\(last.notation)** vừa rồi của bạn rất chuẩn — trùng với nước tối ưu của máy!"
        }
        let capBest = last.boardBefore[best.toR][best.toC]
        let extra = capBest.map { " (có cơ hội ăn **\($0.vietnameseName)**)" } ?? ""
        return "Nước vừa rồi bạn đi **\(last.notation)**. Ngoài ra, ở thế đó bạn có thể cân nhắc **\(bestNote)**\(extra) để tạo áp lực tốt hơn."
    }

    static func answerQuestion(
        userText: String,
        board: [[Piece?]],
        turn: Side,
        history: [MoveRecord],
        playerSide: Side,
        gameOver: Bool,
        apiKey: String
    ) async -> CoachReply {
        let trimmed = userText.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        if !apiKey.isEmpty {
            do {
                let reply = try await askGemini(apiKey: apiKey, userText: trimmed, board: board, turn: turn, history: history, playerSide: playerSide)
                return CoachReply(text: reply, highlightMove: nil)
            } catch {
                let fallback = localAnswer(lower: lower, board: board, turn: turn, history: history, playerSide: playerSide, gameOver: gameOver)
                return CoachReply(
                    text: "Không gọi được Gemini API (\(error.localizedDescription)). Mình trả lời bằng bộ phân tích tại chỗ nhé:\n\n\(fallback.text)",
                    highlightMove: fallback.highlightMove
                )
            }
        }

        return localAnswer(lower: lower, board: board, turn: turn, history: history, playerSide: playerSide, gameOver: gameOver)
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
            if let sug = suggestBestMove(board: board, side: playerSide, historyNotations: history.map(\.notation)) {
                return CoachReply(text: sug.text, highlightMove: sug.move)
            }
            return CoachReply(text: "Không còn nước đi hợp lệ.", highlightMove: nil)
        }

        if lower.contains("đánh giá") || lower.contains("danh gia") || lower.contains("thế cờ") || lower.contains("ai thắng") || lower.contains("ưu thế") {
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
            return try await askGemini(apiKey: apiKey, userText: prompt, board: board, turn: turn, history: history, playerSide: playerSide)
        } catch {
            return fallback
        }
    }

    private static func askGemini(
        apiKey: String,
        userText: String,
        board: [[Piece?]],
        turn: Side,
        history: [MoveRecord],
        playerSide: Side
    ) async throws -> String {
        let fen = XiangqiEngine.toFEN(board, turn: turn)
        let opening = XiangqiEngine.detectOpening(history: history)
        let oppSide = playerSide.opposite
        let movesStr = history.enumerated().map { "\($0.offset + 1).[\($0.element.side.displayName)]\($0.element.notation)" }.joined(separator: " ")
        let lastPlayerNote = history.last(where: { $0.side == playerSide })?.notation ?? "(chưa đi)"
        let lastOppNote = history.last(where: { $0.side == oppSide })?.notation ?? "(chưa đi)"

        let prompt = """
        Bạn là huấn luyện viên Cờ Tướng (Xiangqi) nói tiếng Việt, trả lời ngắn gọn, dễ hiểu.
        Người chơi cầm: \(playerSide.displayName).
        Nước gần nhất của người chơi (\(playerSide.displayName)): \(lastPlayerNote).
        Nước gần nhất của đối thủ (\(oppSide.displayName)): \(lastOppNote).
        Lượt hiện tại: \(turn.displayName).
        Khai cuộc: \(opening).
        Biên bản: \(movesStr.isEmpty ? "(chưa đi)" : movesStr).
        FEN: \(fen).

        Câu hỏi của người chơi: \(userText)
        """

        let models = ["gemini-3.5-flash-lite", "gemini-3.8-flash"]
        var lastErr: Error = URLError(.cannotConnectToHost)

        for model in models {
            guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(apiKey.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? apiKey)") else {
                continue
            }
            var req = URLRequest(url: url, timeoutInterval: 8)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let body: [String: Any] = [
                "contents": [["parts": [["text": prompt]]]],
                "generationConfig": [
                    "maxOutputTokens": 280,
                    "temperature": 0.4
                ]
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let candidates = json["candidates"] as? [[String: Any]],
                   let content = candidates.first?["content"] as? [String: Any],
                   let parts = content["parts"] as? [[String: Any]],
                   let text = parts.first?["text"] as? String, !text.isEmpty {
                    return text
                }
            } else {
                lastErr = URLError(.badServerResponse)
            }
        }
        throw lastErr
    }

    private static func formatNum(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.1f", v)
    }
}

private extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let divisor = pow(10.0, Double(places))
        return (self * divisor).rounded() / divisor
    }
}
