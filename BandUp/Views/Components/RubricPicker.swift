import SwiftUI

/// Self-rating: one slider per criterion, with a plain description of what that band looks like.
struct RubricPicker: View {
    let criteria: [RubricCriterion]
    @Binding var bands: [String: Double]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Rate yourself").font(.headline)
                Text("Move each slider to the description that fits best.").font(.subheadline).foregroundStyle(Theme.soft)
            }
            ForEach(criteria) { c in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(c.name).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(bands[c.name].map { Bands.format($0) } ?? "–")
                            .font(.system(.headline, design: .rounded))
                            .foregroundStyle(bands[c.name] == nil ? Theme.soft : Color.accentColor)
                    }
                    Text(c.question).font(.subheadline).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                    Slider(value: Binding(get: { bands[c.name] ?? 6 }, set: { bands[c.name] = $0 }), in: 4...9, step: 0.5, onEditingChanged: { editing in
                        // The thumb starts at 6, so letting go there without moving it means 6.
                        if !editing, bands[c.name] == nil { bands[c.name] = 6 }
                    })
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

/// The sliders and their save button, for a finished answer.
struct SelfRating: View {
    let criteria: [RubricCriterion]
    @Binding var bands: [String: Double]
    let saved: [String: Double]
    let onSave: () -> Void

    var body: some View {
        let complete = criteria.allSatisfy { bands[$0.name] != nil }
        let isSaved = complete && bands == saved
        VStack(spacing: 16) {
            RubricPicker(criteria: criteria, bands: $bands)
            Button(complete ? (isSaved ? "Rating saved" : "Save my rating") : "Rate all four to save", action: onSave)
                .buttonStyle(SecondaryButtonStyle())
                .disabled(!complete || isSaved)
                .opacity(complete ? 1 : 0.6)
        }
    }
}
