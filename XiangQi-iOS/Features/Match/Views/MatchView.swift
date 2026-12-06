import SwiftUI

struct MatchView: View {
    @Environment(GameViewModel.self) var vm
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.scenePhase) var scenePhase

    @State var inGame = false
    @State var sheet: Panel?
    @State var confirmation: Confirmation?
    @State var showsRematchChoices = false

    enum Panel: String, Identifiable {
        case settings, aiSetup, coach, moves, saves, lobby
        var id: Self { self }
    }

    enum Confirmation: String, Identifiable {
        case resign, newGame, mainMenu

        var id: Self { self }

        var title: String {
            switch self {
            case .resign: "Đầu hàng ván cờ này?"
            case .newGame: "Bắt đầu ván mới?"
            case .mainMenu: "Về menu chính?"
            }
        }

        var actionTitle: String {
            switch self {
            case .resign: "Đầu hàng"
            case .newGame: "Ván mới"
            case .mainMenu: "Về menu chính"
            }
        }

        var message: String {
            switch self {
            case .resign: "Đối phương sẽ được tính thắng ván này."
            case .newGame: "Ván mới sẽ thay thế ván đang chơi."
            case .mainMenu: "Bạn sẽ rời ván đang chơi."
            }
        }
    }

    var accent: Color {
        colorScheme == .dark
            ? Color(red: 1, green: 0.66, blue: 0.58)
            : Color(red: 0.58, green: 0.19, blue: 0.14)
    }

    var body: some View {
        Group {
            if inGame {
                gameScreen
                    .safeAreaInset(edge: .bottom, spacing: 8) {
                        gameToolbar
                            .background {
                                Color.clear
                                    .contentShape(Rectangle())
                                    .onTapGesture { vm.clearSelection() }
                            }
                    }
            } else {
                mainMenu
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .background {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(red: 0.17, green: 0.13, blue: 0.11), Color(red: 0.08, green: 0.08, blue: 0.08)]
                    : [Color(red: 0.98, green: 0.94, blue: 0.87), Color(red: 0.96, green: 0.96, blue: 0.93)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .overlay {
                if inGame && vm.visualTheme != .classic {
                    ThemeBackdropView(theme: vm.visualTheme)
                        .opacity(vm.visualTheme == .woodGrain ? 0.52 : (colorScheme == .dark ? 0.48 : 0.12))
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
            }
        }
        .tint(accent)
        .task(id: scenePhase) {
            if scenePhase == .active {
                await vm.resumePvpRoom()
            } else if scenePhase == .background {
                vm.suspendPvpRoom()
            }
        }
        .onChange(of: vm.gameOver) { showsRematchChoices = false }
        .onChange(of: vm.pvpRoom?.gameId) { showsRematchChoices = false }
        .onChange(of: vm.visibleRematchOffer?.id) { showsRematchChoices = false }
        .sheet(item: $sheet) { panel in
            switch panel {
            case .settings:
                SettingsSheet()
            case .aiSetup:
                AISetupSheet(level: vm.aiLevel, side: vm.sidePreference) { level, side in
                    vm.aiLevel = level
                    vm.sidePreference = side
                    vm.startNewGame(mode: .ai)
                    inGame = true
                    sheet = nil
                }
            case .coach:
                CoachChatSheet()
                    .onAppear {
                        vm.isChatOpen = true
                        vm.unreadChatCount = 0
                    }
                    .onDisappear { vm.isChatOpen = false }
            case .moves:
                MoveHistorySheet()
            case .saves:
                SavedGamesSheet()
            case .lobby:
                PvPLobbySheet(isReplacingGame: inGame) { inGame = true }
            }
        }
        .alert(
            confirmation?.title ?? "",
            isPresented: Binding(
                get: { confirmation != nil },
                set: { if !$0 { confirmation = nil } }
            ),
            presenting: confirmation
        ) { action in
            Button(action.actionTitle, role: .destructive) {
                switch action {
                case .resign: vm.resignGame()
                case .newGame:
                    if vm.mode == .ai {
                        sheet = .aiSetup
                    } else {
                        vm.startNewGame()
                    }
                case .mainMenu: returnToMainMenu()
                }
            }
            Button(action == .newGame ? "Tiếp tục" : "Tiếp tục chơi", role: .cancel) {}
        } message: { action in
            Text(action.message)
        }
    }

    let toolbarHeight: CGFloat = 62
}
