import SwiftUI

struct MetricCardView: View {
    var title: String
    var valueText: String
    var subtitle: String?
    var chart: AnyView
    var theme: MatrixTheme = .default

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.custom(theme.fontName, size: 13).monospaced())
                    .foregroundStyle(theme.glow)
                Spacer()
                Text(valueText)
                    .font(.custom(theme.fontName, size: 13).monospaced())
                    .foregroundStyle(.white.opacity(0.9))
            }

            if let subtitle {
                Text(subtitle)
                    .font(.custom(theme.fontName, size: 11).monospaced())
                    .foregroundStyle(.white.opacity(0.5))
            }

            chart
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 2)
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
