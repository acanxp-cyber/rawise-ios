import SwiftUI
import Charts

struct UsageView: View {
    @Environment(AppState.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var month = 1

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    yearCard
                    monthCard
                    curveCard
                }
                .padding(16)
            }
            .background(Palette.group)
            .navigationTitle(L.s("page.usage"))
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.s("common.close")) { dismiss() }
                }
            }
        }
        .fullSheet()
    }

    private var yearCard: some View {
        let model = store.model
        let names = Fmt.monthNames()
        return Card(title: L.s("usage.months.title"), detail: L.s("usage.months.detail")) {
            Chart(model.current.months, id: \.month) { entry in
                BarMark(
                    x: .value("Month", names[entry.month - 1]),
                    y: .value("kWh", entry.kwh)
                )
                .foregroundStyle(Palette.accent.opacity(0.75))
                .cornerRadius(3)
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                    AxisValueLabel().font(.caption2)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text("\(Int(amount))").font(.caption2)
                        }
                    }
                    AxisGridLine()
                }
            }
            .frame(height: 170)

            KeyValueRow(key: L.s("usage.yearPower"), value: Fmt.kwh(model.annualKwh))
        }
    }

    private var monthCard: some View {
        let model = store.model
        let names = Fmt.monthNames(long: true)
        let entry = model.current.months[month - 1]
        let days = Double(Intervals.daysIn(month: month))

        return Card(title: L.s("usage.field.month"), detail: nil) {
            VStack(alignment: .leading, spacing: 10) {
                Picker(L.s("usage.field.month"), selection: $month) {
                    ForEach(1...12, id: \.self) { value in
                        Text(names[value - 1]).tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                KeyValueRow(key: L.s("overview.usage"), value: Fmt.kwh(entry.kwh))
                KeyValueRow(key: L.s("overview.payToday"), value: Fmt.money(entry.cost))
                Text(L.f("usage.averageDay", ["v": Fmt.kwh(entry.kwh / max(1, days))]))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var curveCard: some View {
        let model = store.model
        let curve = hourlyProfile(model.usage, month: month)
        let currentPlan = plan(model.currentPlanId)
        let peak = currentPlan.seasons.isEmpty
            ? nil
            : seasonFor(currentPlan, month: month).peak

        var points: [CurvePoint] = []
        let houseName = L.s("usage.legend.house")
        let carName = L.s("common.carCharging")

        for hour in 0..<24 {
            points.append(CurvePoint(id: "house-(hour)", hour: hour, kw: curve.base[hour] + curve.heat[hour], series: houseName))
            if store.profile.ev {
                points.append(CurvePoint(id: "car-(hour)", hour: hour, kw: curve.ev[hour], series: carName))
            }
        }

        return Card(title: L.s("usage.curve.title"), detail: L.s("usage.curve.detail")) {
            Chart(points) { point in
                LineMark(
                    x: .value("Hour", point.hour),
                    y: .value("kW", point.kwh)
                )
                .foregroundStyle(by: .value("Series", point.series))
                .interpolationMethod(.catmullRom)
            }
            .chartXScale(domain: 0...23)
            .chartXAxis {
                AxisMarks(values: [0, 6, 12, 18, 23]) { value in
                    AxisValueLabel {
                        if let hour = value.as(Int.self) {
                            Text(Fmt.hourLabel(hour)).font(.caption2)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(String(format: "%.1f", amount)).font(.caption2)
                        }
                    }
                    AxisGridLine()
                }
            }
            .frame(height: 180)

            if let peak {
                Text(L.f("usage.peakLabel", [
                    "a": Fmt.hourLabel(peak.start),
                    "b": Fmt.hourLabel(peak.end),
                ]))
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            if model.data.splitsHeat == false && store.profile.heatPump {
                Text(L.s("usage.heatFromMeter"))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}


private struct CurvePoint: Identifiable {
    let id: String
    let hour: Int
    let kw: Double
    let series: String
}
