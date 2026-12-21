import SwiftUI

/// Self-rating: one slider per criterion, with a plain description of what that band looks like.
struct RubricPicker: View {
    let criteria: [RubricCriterion]
    @Binding var bands: [String: Double]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Rate yourself").font(.headline)
                Text("Move each slider to the description that fits best.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(criteria) { c in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(c.name).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(bands[c.name].map { Bands.format($0) } ?? "–")
                            .font(.system(.headline, design: .rounded))
                            .foregroundStyle(bands[c.name] == nil ? Color.secondary : Color.accentColor)
                    }
                    Text(c.question).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Slider(value: Binding(get: { bands[c.name] ?? 6 }, set: { bands[c.name] = $0 }), in: 4...9, step: 0.5)
                        .accessibilityLabel(c.name)
                        .accessibilityValue(bands[c.name].map { "Band \(Bands.format($0))" } ?? "Not rated")
                    if let b = bands[c.name] {
                        Text(c.text(for: b)).font(.footnote).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if c.id != criteria.last?.id { Divider() }
            }
        }
        .card()
    }
}
