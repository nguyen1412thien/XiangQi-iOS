import SwiftUI

struct GlassModeSegmentedControl: View {
    let selectedMode: GameMode
    let accentColor: Color
    let onSelect: (GameMode) -> Void

    @State private var isDragging = false
    @State private var dragCenterX: CGFloat? = nil
    @State private var hoverIndex: Int? = nil

    private let modes = GameMode.allCases

    var body: some View {
        GeometryReader { geo in
            let segCount = CGFloat(modes.count)
            let innerPad: CGFloat = 3
            let trackW = max(1, geo.size.width - innerPad * 2)
            let segW = trackW / segCount
            let selectedIdx = modes.firstIndex(of: selectedMode) ?? 0
            let activeIdx = hoverIndex ?? selectedIdx

            let restCenterX = innerPad + segW * (CGFloat(selectedIdx) + 0.5)
            let rawCenter = dragCenterX ?? restCenterX
            let clampedCenter = min(max(innerPad + segW * 0.5, rawCenter), geo.size.width - innerPad - segW * 0.5)

            ZStack(alignment: .leading) {
                // Labels layer
                HStack(spacing: 0) {
                    ForEach(Array(modes.enumerated()), id: \.element.id) { idx, m in
                        HStack(spacing: 4) {
                            Image(systemName: m.icon)
                                .font(.caption2.weight(.semibold))
                            Text(m.shortTitle)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(idx == activeIdx ? accentColor : Color.primary.opacity(0.85))
                        .scaleEffect(isDragging && idx == activeIdx ? 1.08 : 1.0)
                        .animation(.easeOut(duration: 0.14), value: activeIdx)
                        .frame(width: segW, height: geo.size.height - innerPad * 2)
                        .contentShape(Rectangle())
                    }
                }
                .padding(.horizontal, innerPad)

                // Floating Liquid Glass refracting lens (App Store style)
                Capsule()
                    .fill(isDragging ? Color.clear : accentColor.opacity(0.18))
                    .glassEffect(.clear.interactive(), in: .capsule)
                    .overlay(
                        Capsule()
                            .stroke(
                                LinearGradient(
                                    colors: [.white.opacity(isDragging ? 0.55 : 0.28), .white.opacity(0.06)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )
                    .frame(width: isDragging ? segW * 1.14 : segW, height: isDragging ? (geo.size.height + 4) : (geo.size.height - innerPad * 2))
                    .position(x: clampedCenter, y: geo.size.height / 2)
                    .allowsHitTesting(false)
                    .animation(isDragging ? nil : .interactiveSpring(response: 0.30, dampingFraction: 0.74), value: clampedCenter)
                    .animation(.interactiveSpring(response: 0.22, dampingFraction: 0.72), value: isDragging)
            }
            .glassEffect(.regular, in: .capsule)
            .contentShape(Capsule())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !isDragging { isDragging = true }
                        dragCenterX = value.location.x
                        let idx = min(max(0, Int((value.location.x - innerPad) / segW)), modes.count - 1)
                        if hoverIndex != idx {
                            if hoverIndex != nil {
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                            hoverIndex = idx
                        }
                    }
                    .onEnded { value in
                        let idx = min(max(0, Int((value.location.x - innerPad) / segW)), modes.count - 1)
                        let chosen = modes[idx]
                        isDragging = false
                        dragCenterX = nil
                        hoverIndex = nil
                        if chosen != selectedMode || chosen == .pvp {
                            UISelectionFeedbackGenerator().selectionChanged()
                            onSelect(chosen)
                        }
                    }
            )
        }
        .frame(width: 192, height: 36)
    }
}
