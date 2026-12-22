import SwiftUI
import SonyHeadphonesKit

/// The active equalizer curve, as the headphones report it. Presets have names like
/// "Heavy" and "Hard"; this shows what they actually do.
struct EqualizerCurve: View {
    let bands: [Int]

    var body: some View {
        let gains = CurveGains(values: bands.map(Double.init))

        ZStack {
            RoundedRectangle(cornerRadius: Radius.control).fill(Surface.well)

            Rectangle()
                .fill(Surface.separator)
                .frame(height: 1)

            CurveShape(gains: gains, closed: true)
                .fill(LinearGradient(
                    colors: [Color.brand.opacity(0.30), Color.brand.opacity(0.04)],
                    startPoint: .top, endPoint: .bottom
                ))
            CurveShape(gains: gains, closed: false)
                .stroke(Color.brand, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.control))
        .frame(height: 60)
        .animation(Motion.transition, value: bands)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Equalizer curve")
        .accessibilityValue(bands.map(String.init).joined(separator: ", "))
    }
}

/// Lets the curve morph from one preset to the next.
struct CurveGains: VectorArithmetic {
    var values: [Double]

    static var zero: CurveGains { CurveGains(values: []) }

    static func + (a: CurveGains, b: CurveGains) -> CurveGains { combine(a, b, +) }
    static func - (a: CurveGains, b: CurveGains) -> CurveGains { combine(a, b, -) }

    mutating func scale(by factor: Double) { values = values.map { $0 * factor } }
    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }

    private static func combine(_ a: CurveGains, _ b: CurveGains, _ op: (Double, Double) -> Double) -> CurveGains {
        CurveGains(values: (0..<max(a.values.count, b.values.count)).map { index in
            op(index < a.values.count ? a.values[index] : 0, index < b.values.count ? b.values[index] : 0)
        })
    }
}

private struct CurveShape: Shape {
    var gains: CurveGains
    /// Closed down to the bottom edge, for the fill under the line.
    let closed: Bool

    var animatableData: CurveGains {
        get { gains }
        set { gains = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let values = gains.values
        guard values.count > 1 else { return Path() }

        // One step of headroom, so a band at the limit isn't drawn on the border.
        let reach = Double(SonyCommands.bandGainRange.upperBound + 1)
        let step = rect.width / CGFloat(values.count - 1)
        let points = values.enumerated().map { index, gain in
            CGPoint(x: rect.minX + CGFloat(index) * step, y: rect.midY - CGFloat(gain / reach) * rect.height / 2)
        }

        var path = Path()
        path.move(to: points[0])
        for (from, to) in zip(points, points.dropFirst()) {
            // Level at each band, so the line never overshoots the gains it stands for.
            let middle = (from.x + to.x) / 2
            path.addCurve(to: to, control1: CGPoint(x: middle, y: from.y), control2: CGPoint(x: middle, y: to.y))
        }
        if closed {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}
