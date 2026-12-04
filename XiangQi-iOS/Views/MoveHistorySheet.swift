import SwiftUI

struct MoveHistorySheet<Board: View>: View {
    private let board: (() -> Board)?

    init(@ViewBuilder board: @escaping () -> Board) {
        self.board = board
    }

    init() where Board == EmptyView {
        board = nil
    }

    @Environment(GameViewModel.self) private var vm
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var currentPly: Int { vm.replayIndex ?? vm.history.count }

    var body: some View {
        NavigationStack {
            Group {
                if let board {
                    GeometryReader { geometry in
                        if geometry.size.width > geometry.size.height {
                            HStack(spacing: 12) {
                                board()
                                history.frame(width: geometry.size.width * 0.45)
                            }
                        } else {
                            VStack(spacing: 12) {
                                board().frame(height: geometry.size.height * 0.62)
                                history
                            }
                        }
                    }
                } else {
                    history
                }
            }
            .padding(.top, 8)
            .navigationTitle("Biên bản (\(vm.history.count) nước)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .presentationDetents(board == nil ? [.medium, .large] : [.large])
        .presentationDragIndicator(.visible)
    }

    private var history: some View {
        VStack(spacing: 12) {
            ReplayControls(onAction: { if board == nil { dismiss() } })

            if vm.history.isEmpty {
                ContentUnavailableView(
                    "Chưa có nước đi",
                    systemImage: "checkerboard.rectangle",
                    description: Text("Hãy đi nước đầu tiên trên bàn cờ.")
                )
            } else {
                ScrollViewReader { proxy in
                    List {
                        ForEach(Array(vm.history.enumerated()), id: \.element.id) { idx, rec in
                            let stepNum = idx + 1
                            let isCurrent = currentPly == stepNum
                            Button {
                                vm.jumpToReplay(stepNum)
                                if board == nil { dismiss() }
                            } label: {
                                let row = dynamicTypeSize.isAccessibilitySize
                                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                                    : AnyLayout(HStackLayout(spacing: 8))
                                row {
                                    Text("\(stepNum).")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .frame(minWidth: 24, alignment: .leading)

                                    Circle()
                                        .fill(rec.side == .red ? Color.red : Color(white: 0.3))
                                        .frame(width: 9, height: 9)
                                        .accessibilityLabel(rec.side.displayName)

                                    Text(XiangqiEngine.toNotation(boardBefore: rec.boardBefore, move: rec.move))
                                        .font(.body.monospaced().weight(.semibold))

                                    if let cap = rec.captured {
                                        Text("ăn \(cap.vietnameseName)")
                                            .font(.caption)
                                            .foregroundStyle(.orange)
                                    }

                                    if rec.isCheck {
                                        Text("Chiếu!")
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(.red.opacity(0.25))
                                            .foregroundStyle(.red)
                                            .clipShape(Capsule())
                                    }

                                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                                    if isCurrent {
                                        Image(systemName: "eye.fill")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .accessibilityHidden(true)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(.rect)
                            }
                            .accessibilityAddTraits(isCurrent ? .isSelected : [])
                            .tint(.primary)
                            .id(stepNum)
                        }
                    }
                    .listStyle(.plain)
                    .onChange(of: currentPly, initial: true) {
                        proxy.scrollTo(max(1, currentPly), anchor: .center)
                    }
                }
            }
        }
    }
}
