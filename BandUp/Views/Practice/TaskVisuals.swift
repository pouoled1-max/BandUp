import Charts
import SwiftUI

// MARK: - Task 1 visuals

/// Whatever the task shows: a chart, a process or two maps.
struct TaskVisualView: View {
    let task: WritingTask
    var body: some View {
        if let chart = task.chart { TaskChartView(spec: chart).card() }
        if let process = task.process { ProcessView(spec: process).card() }
        ForEach(task.maps ?? [], id: \.title) { MapView(spec: $0).card() }
    }
}

struct ProcessView: View {
    let spec: ProcessSpec
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(spec.title).font(.subheadline.weight(.semibold)).padding(.bottom, 12)
            ForEach(Array(spec.steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 0) {
                        Image(systemName: step.icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(width: 42, height: 42)
                            .background(Color.accentColor, in: Circle())
                        if i < spec.steps.count - 1 {
                            Rectangle().fill(Color.accentColor.opacity(0.35)).frame(width: 2).frame(minHeight: 18, maxHeight: .infinity)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title).font(.headline)
                        Text(step.detail).font(.subheadline).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 4)
                    .padding(.bottom, 16)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(i + 1). \(step.title). \(step.detail)")
            }
        }
    }
}

struct TaskChartView: View {
    let spec: ChartSpec

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(spec.title).font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader)
            if let unit = spec.unit { Text(unit).font(.caption).foregroundStyle(Theme.soft) }
            switch spec.type {
            case "line": lineChart
            case "pie": pies
            case "table": table
            default: barChart
            }
        }
    }

    private var barChart: some View {
        Chart {
            ForEach(spec.series, id: \.name) { s in
                ForEach(Array(s.values.enumerated()), id: \.offset) { i, v in
                    BarMark(x: .value("Category", spec.categories[i]), y: .value("Value", v))
                        .foregroundStyle(by: .value("Series", s.name))
                        .position(by: .value("Series", s.name))
                }
            }
        }
        .chartForegroundStyleScale(range: Theme.series)
        .chartLegend(spec.series.count > 1 ? .visible : .hidden)
        .frame(height: 260)
    }

    private var lineChart: some View {
        Chart {
            ForEach(spec.series, id: \.name) { s in
                ForEach(Array(s.values.enumerated()), id: \.offset) { i, v in
                    LineMark(x: .value("Category", spec.categories[i]), y: .value("Value", v))
                        .foregroundStyle(by: .value("Series", s.name))
                    PointMark(x: .value("Category", spec.categories[i]), y: .value("Value", v))
                        .foregroundStyle(by: .value("Series", s.name))
                        .symbol(by: .value("Series", s.name))
                        .symbolSize(36)
                }
            }
        }
        .chartForegroundStyleScale(range: Theme.series)
        .frame(height: 260)
    }

    private var pies: some View {
        VStack(spacing: 18) {
            ForEach(spec.series, id: \.name) { s in
                VStack(spacing: 8) {
                    Text(s.name).font(.subheadline.weight(.semibold))
                    Chart {
                        ForEach(Array(s.values.enumerated()), id: \.offset) { i, v in
                            SectorMark(angle: .value("Share", v), innerRadius: .ratio(0.5), angularInset: 1.5)
                                .foregroundStyle(by: .value("Category", spec.categories[i]))
                                .annotation(position: .overlay) {
                                    Text("\(FeedbackPrompt.format(v))%").font(.caption2.weight(.bold)).foregroundStyle(.white)
                                        .shadow(color: .black.opacity(0.45), radius: 1.5)
                                }
                        }
                    }
                    .chartForegroundStyleScale(range: Theme.series)
                    .frame(height: 220)
                }
            }
        }
    }

    private var table: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                GridRow {
                    Text("")
                    ForEach(spec.series, id: \.name) { Text($0.name).font(.caption.weight(.semibold)) }
                }
                Divider()
                ForEach(Array(spec.categories.enumerated()), id: \.offset) { i, cat in
                    GridRow {
                        Text(cat).font(.subheadline)
                        ForEach(spec.series, id: \.name) { s in
                            Text(s.values.indices.contains(i) ? FeedbackPrompt.format(s.values[i]) : "")
                                .font(.system(.subheadline, design: .rounded))
                        }
                    }
                }
            }
        }
    }
}
