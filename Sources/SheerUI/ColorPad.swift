import SwiftUI

/// Any color, chosen on a square of saturation across and brightness down for the hue picked on the strip under it, above a
/// preview the caller draws in the color as it changes: the freedom of the system's picker, drawn as the product's own.
public struct ColorPad<Preview: View>: View {
    @Environment(\.self) private var environment
    @Environment(\.theme) private var theme
    @Binding private var color: Color
    private let preview: (Color) -> Preview
    /// The hue held while the square is dragged to gray or black, where the color itself no longer carries one.
    @State private var hue: Double?
    @State private var padSize: CGSize = .zero
    @State private var stripWidth: CGFloat = 0

    public init(selection: Binding<Color>, @ViewBuilder preview: @escaping (Color) -> Preview) {
        _color = selection
        self.preview = preview
    }

    public var body: some View {
        let current = HSB(color.resolve(in: environment))
        let hue = hue ?? current.hue
        VStack(alignment: .leading, spacing: Metrics.space16) {
            preview(color)
            pad(hue: hue, current: current)
            strip(hue: hue, current: current)
        }
    }

    private var thumb: CGFloat { Metrics.space24 + Metrics.space4 }

    private func pad(hue: Double, current: HSB) -> some View {
        let shape = RoundedRectangle(cornerRadius: theme.radius.row, style: .continuous)
        return ZStack {
            Color(hue: hue, saturation: 1, brightness: 1)
            LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
            LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom)
        }
        .clipShape(shape)
        .aspectRatio(1.6, contentMode: .fit)
        .overlay(alignment: .topLeading) {
            Circle().fill(current.color).overlay(Circle().strokeBorder(.white, lineWidth: 3)).shadow(color: .black.opacity(0.3), radius: 2)
                .frame(width: thumb, height: thumb)
                .offset(x: current.saturation * padSize.width - thumb / 2, y: (1 - current.brightness) * padSize.height - thumb / 2)
                .allowsHitTesting(false)
        }
        .onGeometryChange(for: CGSize.self) {
            $0.size
        } action: {
            padSize = $0
        }
        .gesture(
            DragGesture(minimumDistance: 0).onChanged { drag in
                guard padSize.width > 0, padSize.height > 0 else { return }
                self.hue = hue
                let saturation = min(max(drag.location.x / padSize.width, 0), 1)
                let brightness = 1 - min(max(drag.location.y / padSize.height, 0), 1)
                color = Color(hue: hue, saturation: saturation, brightness: brightness)
            }
        )
        .accessibilityElement()
        .accessibilityValue(Text(verbatim: current.hex))
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 0.05 : -0.05
            color = Color(hue: hue, saturation: current.saturation, brightness: min(max(current.brightness + step, 0), 1))
        }
    }

    private func strip(hue: Double, current: HSB) -> some View {
        let stops = stride(from: 0.0, through: 1.0, by: 1.0 / 12).map { Color(hue: $0, saturation: 1, brightness: 1) }
        return Capsule()
            .fill(LinearGradient(colors: stops, startPoint: .leading, endPoint: .trailing))
            .frame(height: thumb)
            .overlay(alignment: .leading) {
                Circle().fill(Color(hue: hue, saturation: 1, brightness: 1)).overlay(Circle().strokeBorder(.white, lineWidth: 3))
                    .shadow(color: .black.opacity(0.3), radius: 2)
                    .frame(width: thumb, height: thumb)
                    .offset(x: max(0, min(stripWidth - thumb, hue * stripWidth - thumb / 2)))
                    .allowsHitTesting(false)
            }
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                stripWidth = $0
            }
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { drag in
                    guard stripWidth > 0 else { return }
                    let next = min(max(drag.location.x / stripWidth, 0), 0.999)
                    self.hue = next
                    // A gray has no hue to turn, so the strip gives it the full color of the hue it lands on.
                    let saturation = current.saturation < 0.05 ? 1 : current.saturation
                    let brightness = current.brightness < 0.05 ? 1 : current.brightness
                    color = Color(hue: next, saturation: saturation, brightness: brightness)
                }
            )
            .accessibilityElement()
            .accessibilityAdjustableAction { direction in
                let step = direction == .increment ? 1.0 / 24 : -1.0 / 24
                let next = (hue + step).truncatingRemainder(dividingBy: 1)
                self.hue = next < 0 ? next + 1 : next
                color = Color(hue: self.hue ?? hue, saturation: current.saturation, brightness: current.brightness)
            }
    }
}

struct HSB: Equatable {
    var hue: Double
    var saturation: Double
    var brightness: Double

    init(hue: Double, saturation: Double, brightness: Double) {
        self.hue = hue
        self.saturation = saturation
        self.brightness = brightness
    }

    init?(hex: String) {
        guard hex.count == 6, let value = Int(hex, radix: 16) else { return nil }
        self.init(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    init(_ resolved: Color.Resolved) {
        self.init(red: Double(resolved.red), green: Double(resolved.green), blue: Double(resolved.blue))
    }

    init(red: Double, green: Double, blue: Double) {
        let high = max(red, green, blue)
        let low = min(red, green, blue)
        let span = high - low
        var hue = 0.0
        if span > 0 {
            if high == red {
                hue = ((green - blue) / span).truncatingRemainder(dividingBy: 6)
            } else if high == green {
                hue = (blue - red) / span + 2
            } else {
                hue = (red - green) / span + 4
            }
            hue /= 6
            if hue < 0 { hue += 1 }
        }
        self.init(hue: hue, saturation: high == 0 ? 0 : span / high, brightness: high)
    }

    var color: Color { Color(hue: hue, saturation: saturation, brightness: brightness) }

    var rgb: (red: Double, green: Double, blue: Double) {
        let sector = hue * 6
        let chroma = brightness * saturation
        let second = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
        let (red, green, blue): (Double, Double, Double) =
            switch Int(sector) % 6 {
            case 0: (chroma, second, 0)
            case 1: (second, chroma, 0)
            case 2: (0, chroma, second)
            case 3: (0, second, chroma)
            case 4: (second, 0, chroma)
            default: (chroma, 0, second)
            }
        let lift = brightness - chroma
        return (red + lift, green + lift, blue + lift)
    }

    var hex: String {
        let (red, green, blue) = rgb
        func byte(_ value: Double) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(red), byte(green), byte(blue))
    }

    /// Two colors a person would take for the same one.
    func isClose(to other: HSB, within distance: Double = 0.06) -> Bool {
        let (r1, g1, b1) = rgb
        let (r2, g2, b2) = other.rgb
        return ((r1 - r2) * (r1 - r2) + (g1 - g2) * (g1 - g2) + (b1 - b2) * (b1 - b2)).squareRoot() < distance
    }
}

extension Color {
    /// Whether two colors are close enough to be mistaken for each other in a chart or a bar.
    public func isClose(to other: Color, in environment: EnvironmentValues, within distance: Double = 0.25) -> Bool {
        HSB(resolve(in: environment)).isClose(to: HSB(other.resolve(in: environment)), within: distance)
    }
}
