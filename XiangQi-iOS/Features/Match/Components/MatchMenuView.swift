import SwiftUI

struct MatchMenuView: View, Equatable {
    let canStartNewGame: Bool
    let size: CGFloat
    let openMainMenu: () -> Void
    let openSaves: () -> Void
    let startNewGame: () -> Void

    // The actions use the current match state when selected. Room updates only
    // need to refresh the native menu when its visible options change.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.canStartNewGame == rhs.canStartNewGame &&
        lhs.size == rhs.size
    }

    var body: some View {
        Menu {
            Section {
                Button("Menu", systemImage: "house", action: openMainMenu)
            }
            Section {
                Button("Lưu", systemImage: "tray.and.arrow.down", action: openSaves)
                Button("Ván mới", systemImage: "plus.circle", action: startNewGame)
                    .disabled(!canStartNewGame)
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
