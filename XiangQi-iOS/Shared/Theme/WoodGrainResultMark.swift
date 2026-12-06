import SwiftUI

struct WoodGrainResultMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false
    let won: Bool

    var body: some View {
        let ink: Color = won ? .yellow : .orange
        Image(systemName: won ? "crown.fill" : "flag.checkered")
            .font(.system(size: 32, weight: .semibold))
            .foregroundStyle(ink)
            .frame(width: 58, height: 58)
            .background(ink.opacity(0.16), in: Circle())
            .overlay { Circle().strokeBorder(ink.opacity(0.40), lineWidth: 1) }
            .scaleEffect(revealed || reduceMotion ? 1 : 0.64)
            .rotationEffect(.degrees(revealed || reduceMotion ? 0 : (won ? -18 : 12)))
            .opacity(revealed || reduceMotion ? 1 : 0)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.66)) {
                    revealed = true
                }
            }
    }
}
