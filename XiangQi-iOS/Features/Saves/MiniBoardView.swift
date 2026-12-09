import SwiftUI

struct MiniBoardView: View {
    let fen: String
    var accent: Color = .brown

    private var board: [[Piece?]] {
        if let pos = try? Position(fen: fen) {
            return pos.toBoard()
        }
        return XiangqiEngine.createInitialBoard()
    }

    var body: some View {
        let grid = board
        Canvas { context, size in
            let inset: CGFloat = 4
            let width = max(1, size.width - inset * 2)
            let height = max(1, size.height - inset * 2)
            let dx = width / 8.0
            let dy = height / 9.0

            let bgRect = CGRect(origin: .zero, size: size)
            context.fill(
                Path(roundedRect: bgRect, cornerRadius: 8),
                with: .color(Color(red: 0.92, green: 0.84, blue: 0.69).opacity(0.92))
            )

            var lines = Path()
            for r in 0..<10 {
                let y = inset + CGFloat(r) * dy
                lines.move(to: CGPoint(x: inset, y: y))
                lines.addLine(to: CGPoint(x: inset + width, y: y))
            }
            for c in 0..<9 {
                let x = inset + CGFloat(c) * dx
                if c == 0 || c == 8 {
                    lines.move(to: CGPoint(x: x, y: inset))
                    lines.addLine(to: CGPoint(x: x, y: inset + height))
                } else {
                    lines.move(to: CGPoint(x: x, y: inset))
                    lines.addLine(to: CGPoint(x: x, y: inset + 4 * dy))
                    lines.move(to: CGPoint(x: x, y: inset + 5 * dy))
                    lines.addLine(to: CGPoint(x: x, y: inset + height))
                }
            }
            // Cửu cung
            lines.move(to: CGPoint(x: inset + 3 * dx, y: inset))
            lines.addLine(to: CGPoint(x: inset + 5 * dx, y: inset + 2 * dy))
            lines.move(to: CGPoint(x: inset + 5 * dx, y: inset))
            lines.addLine(to: CGPoint(x: inset + 3 * dx, y: inset + 2 * dy))
            lines.move(to: CGPoint(x: inset + 3 * dx, y: inset + 7 * dy))
            lines.addLine(to: CGPoint(x: inset + 5 * dx, y: inset + 9 * dy))
            lines.move(to: CGPoint(x: inset + 5 * dx, y: inset + 7 * dy))
            lines.addLine(to: CGPoint(x: inset + 3 * dx, y: inset + 9 * dy))

            context.stroke(lines, with: .color(.brown.opacity(0.55)), lineWidth: 0.65)

            let pieceRadius = min(dx, dy) * 0.41
            for r in 0..<10 {
                for c in 0..<9 {
                    guard let piece = grid[r][c] else { continue }
                    let center = CGPoint(x: inset + CGFloat(c) * dx, y: inset + CGFloat(r) * dy)
                    let rect = CGRect(
                        x: center.x - pieceRadius,
                        y: center.y - pieceRadius,
                        width: pieceRadius * 2,
                        height: pieceRadius * 2
                    )
                    let circle = Path(ellipseIn: rect)
                    context.fill(circle, with: .color(Color(red: 0.98, green: 0.94, blue: 0.86)))
                    let strokeColor: Color = piece.side == .red
                        ? Color(red: 0.76, green: 0.14, blue: 0.12)
                        : Color(red: 0.15, green: 0.17, blue: 0.21)
                    context.stroke(circle, with: .color(strokeColor), lineWidth: 1.1)

                    if piece.type == .king {
                        let innerRect = rect.insetBy(dx: 1.4, dy: 1.4)
                        context.fill(Path(ellipseIn: innerRect), with: .color(strokeColor.opacity(0.85)))
                    }
                }
            }
        }
        .frame(width: 46, height: 52)
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(accent.opacity(0.25), lineWidth: 0.8)
        }
        .accessibilityHidden(true)
    }
}
