import SwiftUI

struct MatchMenuView: View, Equatable {
    let isPvP: Bool
    let isLocal: Bool
    let canStartNewGame: Bool
    let size: CGFloat
    let openSettings: () -> Void
    let openMainMenu: () -> Void
    let flipBoard: () -> Void
    let openSaves: () -> Void
    let startNewGame: () -> Void
    let openLobby: () -> Void

    // The actions use the current match state when selected. Room updates only
    // need to refresh the native menu when its visible options change.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.isPvP == rhs.isPvP &&
        lhs.isLocal == rhs.isLocal &&
        lhs.canStartNewGame == rhs.canStartNewGame &&
        lhs.size == rhs.size
    }

    var body: some View {
        Menu {
            Section {
                Button("Cài đặt", systemImage: "gearshape", action: openSettings)
                Button("Menu", systemImage: "house", action: openMainMenu)
            }
            Section {
                if isLocal {
                    Button("Đảo bàn cờ", systemImage: "arrow.up.arrow.down", action: flipBoard)
                        .menuActionDismissBehavior(.disabled)
                }
                Button("Lưu", systemImage: "tray.and.arrow.down", action: openSaves)
                if !isPvP {
                    Button("Ván mới", systemImage: "plus.circle", action: startNewGame)
                        .disabled(!canStartNewGame)
                }
                if isPvP {
                    Button("Phòng trực tuyến", systemImage: "person.2", action: openLobby)
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.title3.weight(.semibold))
                .frame(width: size, height: size)
                .contentShape(.circle)
        }
        .foregroundStyle(.primary)
        .accessibilityLabel("Menu")
        .accessibilityIdentifier("match-menu")
        .glassEffect(.regular.interactive(), in: .circle)
    }
}
