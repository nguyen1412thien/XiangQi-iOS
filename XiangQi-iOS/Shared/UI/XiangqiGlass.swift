import SwiftUI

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
