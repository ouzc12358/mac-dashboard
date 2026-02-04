import SwiftUI

/// Lightweight Matrix rain (always on). Tuned for P0: looks good, not too heavy.
struct MatrixRainView: View {
    var theme: MatrixTheme = .default
    var density: Int = 60
    var speed: Double = 0.55

    @State private var cols: [Column] = []
    @State private var t: CGFloat = 0

    struct Column: Identifiable {
        let id = UUID()
        var x: CGFloat
        var y: CGFloat
        var len: Int
        var phase: CGFloat
    }

    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, size in
                if cols.isEmpty {
                    DispatchQueue.main.async {
                        cols = makeColumns(width: size.width, height: size.height)
                    }
                }

                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(theme.background))

                for c in cols {
                    drawColumn(ctx: &ctx, size: size, col: c)
                }
            }
            .ignoresSafeArea()
            .onReceive(Timer.publish(every: 1.0/30.0, on: .main, in: .common).autoconnect()) { _ in
                t += CGFloat(speed)
            }
        }
    }

    private func makeColumns(width: CGFloat, height: CGFloat) -> [Column] {
        let step: CGFloat = 12
        let n = max(20, Int(width / step))
        return (0..<n).map { i in
            let x = CGFloat(i) * step + 2
            return Column(
                x: x,
                y: CGFloat.random(in: 0..<height),
                len: Int.random(in: 10...28),
                phase: CGFloat.random(in: 0..<1000)
            )
        }
    }

    private func drawColumn(ctx: inout GraphicsContext, size: CGSize, col: Column) {
        let step: CGFloat = 12
        let headY = (col.y + (t + col.phase) * step).truncatingRemainder(dividingBy: max(1, size.height + 300)) - 150

        for j in 0..<col.len {
            let y = headY - CGFloat(j) * step
            if y < -40 || y > size.height + 40 { continue }

            let alpha = max(0, 1.0 - Double(j) / Double(col.len))
            let isHead = (j == 0)
            let color = (isHead ? theme.glow : theme.dim).opacity(alpha)

            let ch = glyph(seed: Int(col.x * 13) + j)
            let text = Text(ch).font(.custom(theme.fontName, size: 12).monospaced())
            ctx.draw(text.foregroundStyle(color), at: CGPoint(x: col.x, y: y), anchor: .topLeading)
        }
    }

    private func glyph(seed: Int) -> String {
        // Katakana-ish + digits
        let pool = Array("アイウエオカキクケコサシスセソタチツテトナニヌネノ0123456789")
        return String(pool[abs(seed) % pool.count])
    }
}
