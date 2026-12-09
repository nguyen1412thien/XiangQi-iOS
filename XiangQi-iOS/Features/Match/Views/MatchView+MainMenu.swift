import SwiftUI

extension MatchView {
    var mainMenu: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 26) {
                    VStack(spacing: 12) {
                        Text("象")
                            .font(.system(size: 43, weight: .semibold, design: .serif))
                            .foregroundStyle(.white)
                            .frame(width: 72, height: 72)
                            .background(vm.visualTheme.sealBackground, in: .rect(cornerRadius: 19))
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
                            if !vm.hasActiveMatch, let autoSave = vm.autoSaveSnapshot {
                                autoSaveResumeCard(autoSave)
                            }
                            modeButton(.ai, title: "AI", subtitle: "Chơi với máy", icon: "cpu")
                            modeButton(.local, title: "2P", subtitle: "Hai người chơi trên cùng thiết bị", icon: "person.2")
                            modeButton(.pvp, title: "PvP", subtitle: "Chơi trực tuyến với người khác", icon: "globe")
                            savedGamesMenuButton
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
                    .foregroundStyle(accent)
                    .frame(width: 48, height: 48)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .xiangqiGlass(Circle(), interactive: true)
            .padding(.horizontal, 20)
            .padding(.top, 6)
        }
        .safeAreaInset(edge: .bottom, spacing: 8) {
            if vm.hasActiveMatch {
                MatchStatusBarView(
                    accent: accent,
                    onOpenLobby: { sheet = .lobby },
                    onTapBar: { inGame = true }
                ) {
                    rematchStatus
                }
                .frame(maxWidth: 440)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
        }
    }

    func modeButton(_ mode: GameMode, title: String, subtitle: String, icon: String) -> some View {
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

    func autoSaveResumeCard(_ snapshot: AutoSaveSnapshot) -> some View {
        HStack(spacing: 12) {
            Button {
                vm.resumeAutoSave()
                inGame = true
            } label: {
                HStack(spacing: 12) {
                    MiniBoardView(fen: snapshot.lastFEN, accent: accent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Tiếp tục ván trước")
                            .font(.headline)
                            .foregroundStyle(accent)
                        Text("\(snapshot.mode.title) · \(snapshot.moveCount) nước · \(snapshot.savedAt.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Image(systemName: "play.circle.fill")
                        .font(.title3)
                        .foregroundStyle(accent)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            Button {
                vm.clearAutoSave()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Bỏ qua ván tự động lưu")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .xiangqiGlass(RoundedRectangle(cornerRadius: 22), interactive: true)
    }

    var savedGamesMenuButton: some View {
        Button {
            sheet = .saves
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "tray.full")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(accent)
                    .frame(width: 36)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ván đã lưu & Lịch sử")
                        .font(.headline)
                    Text(vm.savedGames.isEmpty ? "Chưa có ván nào" : "\(vm.savedGames.count) ván cờ")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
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
}
