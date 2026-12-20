import SwiftUI

/// One accent colour, warm off-white paper, white cards. Dark mode uses the same roles.
enum Theme {
    static let accent = Color.accentColor
    static let paper = Color("Paper")
    static let card = Color("Card")
    /// Text and icons on accent-filled buttons (white in light mode, dark teal in dark mode).
    static let onAccent = Color("OnAccent")
    static let good = Color(red: 0.13, green: 0.55, blue: 0.33)
    static let bad = Color(red: 0.78, green: 0.22, blue: 0.20)
    static let radius: CGFloat = 18

    /// Muted series colours for charts, starting with the accent.
    static let series: [Color] = [.accentColor, Color(white: 0.55), Color(red: 0.80, green: 0.62, blue: 0.36),
                                  Color(red: 0.45, green: 0.72, blue: 0.78), Color(red: 0.29, green: 0.33, blue: 0.40), Color(red: 0.62, green: 0.68, blue: 0.42)]
}

struct CardBackground: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(Color.primary.opacity(0.06)))
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View { modifier(CardBackground(padding: padding)) }

    func screenBackground() -> some View {
        self.background(Theme.paper.ignoresSafeArea())
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = .accentColor
    var textColor: Color = Theme.onAccent
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(textColor)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(tint.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.accentColor)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.accentColor.opacity(configuration.isPressed ? 0.18 : 0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct SectionTitle: View {
    let text: String
    var trailing: String? = nil
    var body: some View {
        HStack {
            Text(text).font(.title3.weight(.semibold))
            Spacer()
            if let trailing { Text(trailing).font(.subheadline).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 4)
        .padding(.top, 8)
    }
}

struct IconBadge: View {
    let systemName: String
    var done = false
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(done ? Theme.good.opacity(0.14) : Color.accentColor.opacity(0.12))
            Image(systemName: done ? "checkmark" : systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(done ? Theme.good : Color.accentColor)
        }
        .frame(width: 38, height: 38)
    }
}

struct ProgressRing: View {
    let value: Double
    var lineWidth: CGFloat = 8
    var body: some View {
        ZStack {
            Circle().stroke(Color.accentColor.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, value)))
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.4), value: value)
        }
    }
}

struct BandCell: View {
    let label: String
    let band: Double?
    var body: some View {
        VStack(spacing: 4) {
            Text(Bands.format(band))
                .font(.system(.title2, design: .rounded).weight(.semibold))
                .foregroundStyle(band == nil ? Color.secondary : Color.primary)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct StatPill: View {
    let icon: String
    let value: String
    let label: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(Color.accentColor).font(.system(size: 15, weight: .semibold))
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.system(.headline, design: .rounded))
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Small rounded label, e.g. "Practice" or "TFNG".
struct Tag: View {
    let text: String
    var color: Color = .accentColor
    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
            .foregroundStyle(color)
    }
}

struct RowLink: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var trailing: String? = nil
    var done = false
    var body: some View {
        HStack(spacing: 14) {
            IconBadge(systemName: icon, done: done)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 8)
            if let trailing { Text(trailing).font(.subheadline).foregroundStyle(.secondary) }
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }
}

extension TimeInterval {
    var clock: String {
        let s = Int(self.rounded(.down))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

extension Int {
    var minutesText: String { self < 60 ? "\(self) min" : "\(self / 60) h \(self % 60) min" }
}
