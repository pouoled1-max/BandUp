import SwiftUI
import UIKit

extension Color {
    init(light: (Double, Double, Double), dark: (Double, Double, Double)) {
        self.init(uiColor: UIColor { t in
            let c = t.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
    }
}

/// One accent colour, warm off-white paper, white cards. Dark mode uses the same roles.
enum Theme {
    static let accent = Color.accentColor
    static let paper = Color("Paper")
    static let card = Color("Card")
    /// Text and icons on accent-filled buttons (white in light mode, dark teal in dark mode).
    static let onAccent = Color("OnAccent")
    /// Secondary text. Darker than the system grey, at least 7:1 on cards in both modes.
    static let soft = Color(light: (0.27, 0.32, 0.34), dark: (0.72, 0.77, 0.79))
    static let good = Color(light: (0.09, 0.45, 0.27), dark: (0.36, 0.80, 0.56))
    static let bad = Color(light: (0.70, 0.17, 0.15), dark: (1.00, 0.55, 0.51))
    static let amber = Color(light: (0.55, 0.36, 0.02), dark: (0.95, 0.74, 0.35))
    static let radius: CGFloat = 18

    /// Colour-blind-safe order for Writing Task 1 visuals only. Everything else in the app uses the accent.
    static let series: [Color] = [
        Color(light: (0.145, 0.490, 0.878), dark: (0.200, 0.549, 0.929)), Color(light: (0.957, 0.447, 0.188), dark: (0.906, 0.400, 0.141)),
        Color(light: (0.000, 0.722, 0.580), dark: (0.000, 0.659, 0.533)), Color(light: (0.949, 0.651, 0.000), dark: (0.824, 0.557, 0.020)),
        Color(light: (0.933, 0.498, 0.675), dark: (0.886, 0.302, 0.545)), Color(light: (0.000, 0.541, 0.090), dark: (0.039, 0.675, 0.137))]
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

    /// Stops the screen from locking while you read or listen without touching it.
    func keepsScreenOn(_ on: Bool) -> some View {
        self
            .onChange(of: on, initial: true) { _, value in UIApplication.shared.isIdleTimerDisabled = value }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

enum Keyboard {
    @MainActor static func hide() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = .accentColor
    var textColor: Color = Theme.onAccent
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(textColor)
            .multilineTextAlignment(.center)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(tint.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.accentColor)
            .multilineTextAlignment(.center)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.accentColor.opacity(configuration.isPressed ? 0.18 : 0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct SectionTitle: View {
    let text: String
    var trailing: String? = nil
    var body: some View {
        HStack {
            Text(text).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Spacer()
            if let trailing { Text(trailing).font(.subheadline).foregroundStyle(Theme.soft) }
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
        .accessibilityHidden(true)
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
                .foregroundStyle(band == nil ? Theme.soft : Color.primary)
            Text(label).font(.caption).foregroundStyle(Theme.soft).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(band == nil ? "No estimate yet" : "Band \(Bands.format(band))")
    }
}

/// The four skill bands side by side, or two by two when the text is very large.
struct BandRow: View {
    let bands: [Skill: Double]
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        if typeSize.isAccessibilitySize {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) { cells }
        } else {
            HStack { cells }
        }
    }

    private var cells: some View {
        ForEach(Skill.allCases) { BandCell(label: $0.title, band: bands[$0]) }
    }
}

/// Figures side by side, or stacked when the text is very large.
struct StatRow<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout())
        layout { content() }
    }
}

struct StatPill: View {
    let icon: String
    let value: String
    let label: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(Color.accentColor).font(.system(size: 15, weight: .semibold)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.system(.headline, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                Text(label).font(.caption).foregroundStyle(Theme.soft).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let large = typeSize.isAccessibilitySize
        HStack(spacing: 14) {
            IconBadge(systemName: icon, done: done)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(Theme.soft).lineLimit(large ? nil : 2).multilineTextAlignment(.leading) }
                if large, let trailing { Text(trailing).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.soft) }
            }
            Spacer(minLength: 8)
            if !large, let trailing { Text(trailing).font(.subheadline).foregroundStyle(Theme.soft) }
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Done" : "")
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

/// Rows inside a card with dividers between them.
struct CardList<Data: RandomAccessCollection, Row: View>: View {
    let data: Data
    @ViewBuilder let row: (Data.Element) -> Row

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(data.enumerated()), id: \.offset) { i, item in
                row(item).padding(.vertical, 10)
                if i < data.count - 1 { Divider().padding(.leading, 52) }
            }
        }
        .card(padding: 14)
    }
}

struct NavRow: View {
    let route: Route
    let icon: String
    let title: String
    var subtitle: String? = nil
    var trailing: String? = nil
    var done = false
    var body: some View {
        NavigationLink(value: route) {
            RowLink(icon: icon, title: title, subtitle: subtitle, trailing: trailing, done: done)
        }
        .buttonStyle(.plain)
    }
}

/// Arabic meaning, on the right where Arabic starts.
struct ArabicText: View {
    let text: String
    var font: Font = .title3
    var body: some View {
        Text(text)
            .font(font)
            .environment(\.layoutDirection, .rightToLeft)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
