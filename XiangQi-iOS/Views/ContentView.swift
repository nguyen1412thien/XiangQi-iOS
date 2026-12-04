import SwiftUI

struct ContentView: View {
    @Environment(GameViewModel.self) private var vm
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    @State private var inGame = false
    @State private var sheet: Panel?
    @State private var confirmation: Confirmation?
    @State private var showsRematchChoices = false

    private enum Panel: String, Identifiable {
        case settings, aiSetup, coach, moves, saves, lobby
        var id: Self { self }
    }

    private enum Confirmation: String, Identifiable {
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

    private var accent: Color {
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
                        .opacity(colorScheme == .dark ? 0.48 : 0.12)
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

    private var mainMenu: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 26) {
                    VStack(spacing: 12) {
                        Text("象")
                            .font(.system(size: 43, weight: .semibold, design: .serif))
                            .foregroundStyle(.white)
                            .frame(width: 72, height: 72)
                            .background(Color(red: 0.59, green: 0.19, blue: 0.14), in: .rect(cornerRadius: 19))
                            .overlay {
                                RoundedRectangle(cornerRadius: 15)
                                    .strokeBorder(.white.opacity(0.45), lineWidth: 1)
                                    .padding(5)
                            }
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity)
                    .background {
                        Canvas { context, size in
                            let step: CGFloat = 20
                            var lines = Path()
                            for x in stride(from: step / 2, to: size.width, by: step) {
                                lines.move(to: CGPoint(x: x, y: 0))
                                lines.addLine(to: CGPoint(x: x, y: size.height))
                            }
                            for y in stride(from: step / 2, to: size.height, by: step) {
                                lines.move(to: CGPoint(x: 0, y: y))
                                lines.addLine(to: CGPoint(x: size.width, y: y))
                            }
                            context.stroke(lines, with: .color(accent.opacity(0.18)), lineWidth: 1)
                        }
                        .padding(.vertical, -14)
                        .mask(RadialGradient(colors: [.black, .clear], center: .center, startRadius: 34, endRadius: 148))
                        .accessibilityHidden(true)
                    }

                    GlassEffectContainer(spacing: 0) {
                        VStack(spacing: 10) {
                            modeButton(.ai, title: "AI", subtitle: "Chơi với máy", icon: "cpu")
                            modeButton(.local, title: "2P", subtitle: "Hai người chơi trên cùng thiết bị", icon: "person.2")
                            modeButton(.pvp, title: "PvP", subtitle: "Chơi trực tuyến với người khác", icon: "globe")
                        }
                    }
                }
                .frame(maxWidth: 390)
                .padding(.horizontal, 20)
                .padding(.vertical, 54)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .overlay(alignment: .topTrailing) {
            Button {
                sheet = .settings
            } label: {
                Label("Cài đặt", systemImage: "gearshape")
                    .labelStyle(.iconOnly)
                    .font(.title3.weight(.semibold))
                    .frame(width: 48, height: 48)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .xiangqiGlass(Circle(), interactive: true)
            .padding(.horizontal, 20)
            .padding(.top, 6)
        }
    }

    private func modeButton(_ mode: GameMode, title: String, subtitle: String, icon: String) -> some View {
        Button {
            switch mode {
            case .ai: sheet = .aiSetup
            case .pvp: sheet = .lobby
            case .local:
                vm.startNewGame(mode: .local)
                inGame = true
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(accent)
                    .frame(width: 36)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 64)
            .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .xiangqiGlass(RoundedRectangle(cornerRadius: 22), interactive: true)
    }

    private var gameScreen: some View {
        GeometryReader { geometry in
            let size = geometry.size
            Group {
                if size.width >= 650 && size.height < 550 {
                    HStack(spacing: 14) {
                        boardArea
                        ScrollView {
                            VStack(spacing: 12) {
                                statusGlassPill
                                aiStats
                                replayControls
                            }
                        }
                        .frame(width: min(350, size.width * 0.45))
                    }
                } else if dynamicTypeSize.isAccessibilitySize || size.height < 420 {
                    ScrollView {
                        VStack(spacing: 10) {
                            statusGlassPill
                            aiStats
                            boardArea.frame(height: min(size.width * 1.12, 580))
                                .padding(.horizontal, -6.5)
                                .offset(y: 18)
                            replayControls
                        }
                    }
                } else {
                    VStack(spacing: 8) {
                        statusGlassPill
                        aiStats
                        boardArea
                            .padding(.horizontal, -6.5)
                            .offset(y: 18)
                        replayControls
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: 1100, maxHeight: .infinity)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var aiStats: some View {
        if vm.mode == .ai && vm.winStreak >= 2 {
            Label("\(vm.winStreak)", systemImage: "bolt.fill")
                .accessibilityLabel("Chuỗi \(vm.winStreak) trận thắng")
                .font(.caption.monospacedDigit().weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 4)
        }
    }

    private var boardArea: some View {
        boardView.overlay {
            if vm.gameOver && vm.replayIndex == nil {
                gameOverOverlay
                    .padding(8)
            }
        }
    }

    private var boardView: some View {
        SpriteKitBoardView(
            board: vm.displayedBoard,
            theme: vm.visualTheme,
            pieceStyle: vm.pieceStyle,
            isFlipped: vm.isBoardFlipped,
            selected: vm.replayIndex == nil ? vm.selectedSquare : nil,
            legalMoves: vm.replayIndex == nil ? vm.legalMovesForSelected : [],
            lastMove: vm.displayedLastMove,
            coachMove: vm.replayIndex == nil ? vm.coachHighlightMove : nil,
            inCheckSide: vm.replayIndex == nil ? vm.inCheckSide : nil,
            moveAudioID: vm.moveAudioID,
            moveIsCheck: vm.moveIsCheck,
            undoMove: vm.undoMove,
            undoMoveAudioID: vm.undoMoveAudioID,
            onMoveContact: { vm.playMoveAudio(id: $0) },
            onCheckCue: { vm.playCheckAudio(id: $0) },
            onUndoMoveContact: { vm.playUndoMoveAudio(id: $0) },
            onSquareTapped: { vm.handleSquareTap(r: $0, c: $1) }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private var replayControls: some View {
        let isVisible = vm.replayIndex != nil
        return ReplayControls()
            .opacity(isVisible ? 1 : 0)
            .allowsHitTesting(isVisible)
            .accessibilityHidden(!isVisible)
    }

    // MARK: - Status Pill
    private var statusGlassPill: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Circle()
                    .fill(vm.turn == .red ? Color.red : Color(white: 0.25))
                    .overlay(Circle().stroke(.white.opacity(0.6), lineWidth: 1))
                    .frame(width: 11, height: 11)

                ZStack(alignment: .leading) {
                    Text(vm.statusText)
                        .opacity(vm.replayIndex == nil ? 1 : 0)
                        .accessibilityHidden(vm.replayIndex != nil)
                    Text("Đang xem lại nước \(vm.replayIndex ?? vm.history.count)/\(vm.history.count)")
                        .opacity(vm.replayIndex == nil ? 0 : 1)
                        .accessibilityHidden(vm.replayIndex == nil)
                }
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)

                if vm.mode == .ai {
                    ProgressView()
                        .controlSize(.mini)
                        .opacity(vm.isAIThinking ? 1 : 0)
                        .accessibilityHidden(!vm.isAIThinking)
                }
            }

            // Keep the board geometry stable when the opening name first appears.
            Text(vm.openingName)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .opacity(vm.history.isEmpty ? 0 : 1)
                .accessibilityHidden(vm.history.isEmpty)

            if vm.mode == .pvp, let error = vm.pvpMoveError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            if vm.mode == .pvp, vm.gameOver, vm.replayIndex != nil {
                rematchStatus
            }

            if vm.mode == .pvp, vm.pvpRoom != nil {
                MatchClockView(vm: vm)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
    }

    private let toolbarHeight: CGFloat = 62

    private var gameToolbar: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                if vm.mode == .ai && !dynamicTypeSize.isAccessibilitySize {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        gameToolbarButtons.frame(maxWidth: 260)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 4)
                    .glassEffect(.regular, in: .capsule)
                    .frame(maxWidth: .infinity)
                } else {
                    gameToolbarButtons
                        .padding(.horizontal, 4)
                        .glassEffect(.regular, in: .capsule)
                        .frame(maxWidth: vm.mode == .local && !dynamicTypeSize.isAccessibilitySize ? 236 : .infinity)
                }

                if vm.mode == .local && !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }

                matchMenu
            }
            .frame(maxWidth: 440)
            .padding(.horizontal, 20)
        }
    }

    private var gameToolbarButtons: some View {
        HStack(spacing: 0) {
            if vm.mode != .pvp {
                toolbarButton("Lùi", icon: "chevron.backward") {
                    vm.undoLastMove()
                }
                .disabled(!vm.canUndoMove)
            }
            toolbarButton("Biên bản", icon: "list.number") {
                sheet = .moves
            }
            if vm.mode != .local {
                toolbarButton(vm.mode == .pvp ? "Chat" : "Cố vấn", icon: vm.mode == .pvp ? "bubble.left.and.bubble.right" : "sparkles",
                              badge: vm.unreadChatCount) { sheet = .coach }
                    .accessibilityHint(vm.mode == .pvp ? Text("Mở chat PvP") : Text("Mở cố vấn"))
            }
            toolbarButton("Đầu hàng", icon: "flag.fill", foreground: accent) { confirmation = .resign }
                .disabled(vm.gameOver)
        }
    }

    private func toolbarButton(
        _ title: String, icon: String, badge: Int = 0, foreground: Color = .primary,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            toolbarLabel(icon: icon, title: title, badge: badge)
                .foregroundStyle(foreground)
        }
        .buttonStyle(.plain)
    }

    private var matchMenu: some View {
        MatchMenuView(
            isPvP: vm.mode == .pvp,
            canStartNewGame: vm.mode != .pvp || vm.canOfferRematch,
            size: toolbarHeight,
            openSettings: { sheet = .settings },
            openMainMenu: {
                if vm.gameOver {
                    returnToMainMenu()
                } else {
                    confirmation = .mainMenu
                }
            },
            openSaves: { sheet = .saves },
            startNewGame: requestNewGame,
            openLobby: { sheet = .lobby }
        )
        .equatable()
    }

    private func requestNewGame() {
        if vm.mode == .pvp && !vm.canOfferRematch { return }
        if vm.gameOver {
            if vm.mode == .ai {
                showsRematchChoices = false
                vm.startNewGame(mode: .ai)
            } else {
                vm.jumpToReplay(nil)
                showsRematchChoices = true
            }
        } else {
            confirmation = .newGame
        }
    }

    private func playAgain(swapSides: Bool) {
        if vm.mode == .pvp {
            vm.offerRematch(swapSides: swapSides)
        } else {
            vm.startNewGame(preferredSide: swapSides ? vm.playerSide.opposite : vm.playerSide)
        }
    }

    private func returnToMainMenu() {
        vm.stopAutoReplay()
        if vm.mode == .pvp { vm.leavePvpRoom() }
        inGame = false
    }

    private func toolbarLabel(icon: String, title: String, badge: Int = 0) -> some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: icon)
                    .font(.system(size: 21, weight: .semibold))
                    .frame(width: 26, height: 25)
                if badge > 0 {
                    Text(badge > 99 ? "99+" : "\(badge)")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(.red)
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                        .offset(x: 9, y: -5)
                        .accessibilityHidden(true)
                }
            }
            Text(title)
                .font(title == "Đầu hàng" ? .caption2.weight(.semibold) : .caption.weight(.semibold))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.85)
                .allowsTightening(true)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 7)
        .frame(minWidth: 44, maxWidth: .infinity, minHeight: toolbarHeight)
        .contentShape(.rect)
        .accessibilityLabel(title)
        .accessibilityValue(badge > 0 ? "\(badge)" : "")
    }

    // MARK: - Game Over Overlay
    private var gameOverOverlay: some View {
        VStack(spacing: 12) {
            Image(systemName: vm.winner == vm.playerSide ? "crown.fill" : "flag.checkered")
                .font(.system(size: 36))
                .foregroundStyle(vm.winner == vm.playerSide ? .yellow : .orange)

            Text(vm.winner.map { "\($0.displayName) Thắng!" } ?? "Hòa Cờ")
                .font(.title2.bold())

            Text(vm.gameOverReason)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            let showChoices = showsRematchChoices && (vm.mode != .pvp || vm.canOfferRematch)
            if !showChoices {
                HStack(spacing: 8) { gameOverActions }
            }

            if vm.mode == .pvp {
                rematchStatus
            }

            if showChoices {
                HStack(spacing: 8) {
                    swapSidesButton

                    Button { playAgain(swapSides: false) } label: {
                        gameOverButtonLabel("Đánh lại", fillsWidth: true)
                    }
                    .buttonStyle(.glassProminent)
                }
                .disabled(vm.isSendingRematch)
            } else if vm.mode == .pvp && vm.pvpRoom?.supportsRematch == false {
                Text("Máy chủ chưa hỗ trợ đánh lại trong phòng.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? 320 : 224)
        .multilineTextAlignment(.center)
        .padding(20)
        .xiangqiGlass(RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.4), radius: 20)
    }

    private var swapSidesButton: some View {
        Button { playAgain(swapSides: true) } label: {
            gameOverButtonLabel("Đổi phe", fillsWidth: true)
        }
        .buttonStyle(.glass)
    }

    @ViewBuilder
    private var gameOverActions: some View {
        Button {
            vm.jumpToReplay(vm.history.count)
        } label: {
            gameOverButtonLabel("Xem lại", fillsWidth: true)
        }
        .buttonStyle(.glass)
        .disabled(vm.history.isEmpty)
        .accessibilityHint(vm.history.isEmpty ? Text("Ván này chưa có nước đi") : Text(""))

        Button(action: requestNewGame) {
            gameOverButtonLabel("Ván mới", fillsWidth: true)
        }
        .buttonStyle(.glassProminent)
        .disabled(vm.mode == .pvp && (!vm.canOfferRematch || vm.isSendingRematch))
    }

    private func gameOverButtonLabel(_ title: LocalizedStringKey, fillsWidth: Bool = false) -> some View {
        Text(title)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minWidth: fillsWidth ? 0 : 74, maxWidth: fillsWidth ? .infinity : nil, minHeight: 32)
    }

    @ViewBuilder
    private var rematchStatus: some View {
        if let offer = vm.visibleRematchOffer {
            VStack(spacing: 8) {
                if vm.sentRematchOffer(offer) {
                    Text(offer.swapSides ? "Đang chờ đối thủ đồng ý đổi phe…" : "Đang chờ đối thủ đồng ý đánh lại…")
                        .font(.subheadline)
                    Button { vm.cancelRematch(offer) } label: {
                        gameOverButtonLabel("Hủy lời mời")
                    }
                    .buttonStyle(.bordered)
                } else {
                    Text(offer.swapSides ? "Đối thủ mời đánh lại và đổi phe." : "Đối thủ mời đánh lại, giữ nguyên phe.")
                        .font(.subheadline)
                    ViewThatFits(in: .horizontal) {
                        if !dynamicTypeSize.isAccessibilitySize {
                            HStack(spacing: 8) { rematchResponseButtons(for: offer) }
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        VStack(spacing: 8) { rematchResponseButtons(for: offer) }
                    }
                }
            }
            .disabled(vm.isSendingRematch)
        }

        if vm.isSendingRematch {
            ProgressView()
                .controlSize(.small)
                .accessibilityLabel("Đang gửi yêu cầu đánh lại")
        }

        if let error = vm.pvpRematchError {
            Text(error)
                .font(.caption)
                .foregroundStyle(.red)
        } else if let notice = vm.pvpRematchNotice {
            Text(notice)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func rematchResponseButtons(for offer: PvPRematchOffer) -> some View {
        Button { vm.respondToRematch(offer, accept: true) } label: {
            gameOverButtonLabel("Đồng ý")
        }
        .buttonStyle(.glassProminent)

        Button { vm.respondToRematch(offer, accept: false) } label: {
            gameOverButtonLabel("Từ chối")
        }
        .buttonStyle(.bordered)
    }
}


private struct MatchClockView: View {
    let vm: GameViewModel

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                clockLabels
            }
            VStack(alignment: .leading, spacing: 4) {
                clockLabels
            }
        }
        .font(.caption.monospacedDigit().weight(.semibold))
    }

    @ViewBuilder
    private var clockLabels: some View {
        Text("Đỏ: \(formatMs(vm.pvpRedTimeMs))")
            .foregroundStyle(.red)
            .fixedSize(horizontal: true, vertical: false)
        Text("Đen: \(formatMs(vm.pvpBlackTimeMs))")
            .fixedSize(horizontal: true, vertical: false)
        if let remaining = vm.pvpMoveTimeLeftMs {
            Text("Nước: \(max(0, remaining / 1000))s")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private func formatMs(_ ms: Int) -> String {
        let totalSec = max(0, ms / 1000)
        return String(format: "%02d:%02d", totalSec / 60, totalSec % 60)
    }
}

private struct MatchMenuView: View, Equatable {
    let isPvP: Bool
    let canStartNewGame: Bool
    let size: CGFloat
    let openSettings: () -> Void
    let openMainMenu: () -> Void
    let openSaves: () -> Void
    let startNewGame: () -> Void
    let openLobby: () -> Void

    // The actions use the current match state when selected. Room updates only
    // need to refresh the native menu when its visible options change.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.isPvP == rhs.isPvP &&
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
                Button("Lưu", systemImage: "tray.and.arrow.down", action: openSaves)
                Button("Ván mới", systemImage: "plus.circle", action: startNewGame)
                    .disabled(!canStartNewGame)
                if isPvP {
                    Button("Phòng PvP", systemImage: "person.2", action: openLobby)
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


extension View {
    func xiangqiGlass<S: Shape>(_ shape: S, interactive: Bool = false) -> some View {
        modifier(XiangqiGlass(shape: shape, interactive: interactive))
    }
}

private struct XiangqiGlass<S: Shape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let shape: S
    let interactive: Bool

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
                .overlay { shape.stroke(.primary.opacity(0.15), lineWidth: 1).allowsHitTesting(false) }
        } else {
            content.glassEffect(.regular.interactive(interactive && !reduceMotion), in: shape)
        }
    }
}

private struct AISetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State var level: Int
    @State var side: SidePreference
    let onStart: (Int, SidePreference) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Picker("Độ khó", selection: $level) {
                    ForEach(1...10, id: \.self) { level in
                        Text(AILevelInfo.title(for: level)).tag(level)
                    }
                }
                Picker("Phe của bạn", selection: $side) {
                    ForEach(SidePreference.allCases) { side in
                        Text(side.title).tag(side)
                    }
                }
                Button("Bắt đầu") { onStart(level, side) }
                    .frame(maxWidth: .infinity)
                    .fontWeight(.semibold)
            }
            .contentMargins(.top, 0, for: .scrollContent)
            .navigationTitle("Chơi với máy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Label("Đóng", systemImage: "xmark")
                            .labelStyle(.iconOnly)
                    }
                }
            }
        }
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(245), .large])
    }
}
