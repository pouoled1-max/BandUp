import SwiftUI

/// Draws a plan or map from a MapSpec. VoiceOver reads the written summary instead.
struct MapView: View {
    let spec: MapSpec

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(spec.title).font(.subheadline.weight(.semibold))
                Spacer()
                if spec.compass {
                    Label("N", systemImage: "arrow.up").font(.caption.weight(.bold)).foregroundStyle(Theme.soft)
                }
            }
            GeometryReader { geo in
                let scale = geo.size.width / 100
                ZStack(alignment: .topLeading) {
                    ForEach(Array(spec.shapes.enumerated()), id: \.offset) { _, s in shape(s, scale) }
                    ForEach(spec.markers, id: \.key) { m in
                        Text(m.key)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.onAccent)
                            .frame(width: 28, height: 28)
                            .background(Color.accentColor, in: Circle())
                            .position(x: m.x * scale, y: m.y * scale)
                    }
                }
            }
            .aspectRatio(100 / spec.height, contentMode: .fit)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spec.title)
        .accessibilityValue(spec.summary)
    }

    private func shape(_ s: MapSpec.Shape, _ scale: CGFloat) -> some View {
        let w = s.w * scale, h = s.h * scale
        let radius: CGFloat = s.kind == "water" && s.w > 20 ? min(w, h) / 2 : 3
        return RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(fill(s.kind))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(stroke(s.kind), lineWidth: 1))
            .overlay {
                if let label = s.label {
                    // Narrow, tall shapes such as a river carry their name sideways.
                    if h > w * 2.5 {
                        Text(label).font(.system(size: 11, weight: .semibold)).foregroundStyle(ink(s.kind)).fixedSize().rotationEffect(.degrees(-90))
                            .offset(y: h * 0.27)   // below the road that crosses the middle
                    } else {
                        Text(label).font(.system(size: 12, weight: .semibold)).foregroundStyle(ink(s.kind))
                            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6).padding(2)
                    }
                }
            }
            .frame(width: w, height: h)
            .offset(x: s.x * scale, y: s.y * scale)
    }

    private func fill(_ kind: String) -> Color {
        switch kind {
        case "floor": return Color.primary.opacity(0.03)
        case "room", "building": return Color(light: (0.90, 0.92, 0.92), dark: (0.20, 0.23, 0.25))
        case "desk": return Color(light: (0.80, 0.85, 0.86), dark: (0.28, 0.33, 0.35))
        case "entrance": return .clear
        case "grass": return Color(light: (0.93, 0.96, 0.91), dark: (0.12, 0.17, 0.14))
        case "trees": return Color(light: (0.76, 0.87, 0.74), dark: (0.17, 0.30, 0.21))
        case "field": return Color(light: (0.95, 0.91, 0.76), dark: (0.29, 0.27, 0.17))
        case "water": return Color(light: (0.73, 0.86, 0.94), dark: (0.14, 0.29, 0.38))
        case "road", "paved": return Color(light: (0.82, 0.83, 0.84), dark: (0.27, 0.29, 0.31))
        default: return Color(light: (0.86, 0.82, 0.74), dark: (0.36, 0.33, 0.28))   // path
        }
    }

    private func stroke(_ kind: String) -> Color {
        switch kind {
        case "room", "building", "desk", "floor": return Color.primary.opacity(0.35)
        default: return .clear
        }
    }

    private func ink(_ kind: String) -> Color { Color.primary }
}
