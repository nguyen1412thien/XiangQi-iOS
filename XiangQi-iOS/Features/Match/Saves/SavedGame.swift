import Foundation

struct SavedGame: Identifiable, Codable {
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
