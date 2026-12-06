import Foundation

struct ChatMessage: Identifiable, Equatable {
    enum Sender: Equatable {
        case user
        case coach
        case opponent
        case system
    }

    let id: UUID
    let sender: Sender
    let text: String
    let senderName: String?
    let isPrivateCoach: Bool
    let suggestedMove: Move?
    let timestamp: Date

    init(
        id: UUID = UUID(),
        sender: Sender,
        text: String,
        senderName: String? = nil,
        isPrivateCoach: Bool = false,
        suggestedMove: Move? = nil,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.sender = sender
        self.text = text
        self.senderName = senderName
        self.isPrivateCoach = isPrivateCoach
        self.suggestedMove = suggestedMove
        self.timestamp = timestamp
    }
}
