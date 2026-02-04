import SwiftUI

struct MetricCardView: View {
    enum Style {
        case compact
        case large
    }

    var title: String
    var valueText: String
    var subtitle: String?
    var chart: AnyView?
    var style: Style = .compact
    var theme: MatrixTheme = .default

    private var titleSize: CGFloat { style == .large ? 15 : 13 }
    private var valueSize: CGFloat { style == .large ? 22 : 13 }
    private var subtitleSize: CGFloat { style == .large ? 12 : 11 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.custom(theme.fontName, size: titleSize).monospaced())
                    .foregroundStyle(theme.glow)
                Spacer()
                Text(valueText)
                    .font(.custom(theme.fontName, size: valueSize).monospaced())
                    .foregroundStyle(.white.opacity(0.92))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }

            if let subtitle {
                Text(subtitle)
                    .font(.custom(theme.fontName, size: subtitleSize).monospaced())
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }

            if let chart {
                chart
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.top, 2)
            } else {
                Spacer(minLength: 0)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.black.opacity(0.55))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(theme.dim.opacity(0.9), lineWidth: 1)
                )
        )
    }
}
