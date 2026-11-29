import SwiftUI
import Charts

struct OverviewView: View {
    @Environment(AppState.self) private var store
    @State private var showUsage = false
    @State private var showAlerts = false
    @State private var showLegal = false

    var body: some View {
        let model = store.model
        let bestPlan = plan(model.best.planId)
        let bestName = model.best.needsOvernightCharging
            ? L.f("withOvernight", ["plan": bestPlan.name])
            : bestPlan.name

        ScrollView {
            VStack(spacing: 14) {
                if !store.legalAcknowledged {
                    disclaimerBanner
                }

                stats(model, bestName: bestName)
                advice(model, bestPlan: bestPlan, bestName: bestName)
                chart(model)
                alertBlock(model)

                NoteText(
                    text: L.f("overview.note", [
                        "range": Fmt.monthRange(1, 12),
                    ])
                )
            }
            .padding(16)
        }
        .background(Palette.group)
        .navigationTitle(L.s("page.overview"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                LanguageButton()
            }
        }
        .sheet(isPresented: $showUsage) { UsageView() }
        .sheet(isPresented: $showAlerts) { AlertsView() }
        .sheet(isPresented: $showLegal) { LegalView() }
    }

    private var disclaimerBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L.s("legal.banner"))
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button(L.s("legal.ack")) { store.acknowledgeLegal() }
                    .font(.footnote.weight(.semibold))
                Button(L.s("legal.read")) { showLegal = true }
                    .font(.footnote)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Palette.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func stats(_ model: Model, bestName: String) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            StatTile(
                label: L.s("overview.payToday"),
                value: Fmt.money(model.current.annual / 12),
                caption: L.s("overview.saveYear")
            )
            StatTile(
                label: L.s("overview.lowest"),
                value: Fmt.money(model.best.annual / 12),
                caption: bestName,
                tint: Palette.saved
            )
            StatTile(
                label: L.s("overview.save"),
                value: Fmt.money(model.savings),
                caption: L.s("overview.saveYear"),
                tint: model.savings > 1 ? Palette.saved : .secondary
            )
            StatTile(
                label: L.s("overview.usage"),
                value: Fmt.kwh(model.annualKwh),
                caption: L.s("usage.yearPower")
            )
        }
    }

    @ViewBuilder
    private func advice(_ model: Model, bestPlan: Plan, bestName: String) -> some View {
        if model.savings > 1 {
            Card(title: L.s("overview.lowest"), detail: nil) {
                Text(L.f("aYear", ["v": Fmt.money(model.savings)]))
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Palette.saved)
                    .monospacedDigit()

                if model.best.planId != model.currentPlanId {
                    Button {
                        store.setCurrentPlanId(model.best.planId)
                    } label: {
                        Text(L.f("common.switchTo", ["plan": bestPlan.name]))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }

                Text(L.f("grid.switched", ["plan": bestPlan.name, "utility": Utility.short]))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        } else if model.best.planId == model.currentPlanId {
            Card(title: L.s("overview.nothingToChange"), detail: bestName) {
                EmptyView()
            }
        }
    }

    private func chart(_ model: Model) -> some View {
        let names = Fmt.monthNames()
        return Card(title: L.s("overview.months.title"), detail: L.f("overview.months.detail", ["current": plan(model.currentPlanId).name, "best": model.best.planName])) {
            Chart(model.current.months, id: \.month) { month in
                BarMark(
                    x: .value("Month", names[month.month - 1]),
                    y: .value("Cost", month.cost)
                )
                .foregroundStyle(Palette.accent.opacity(0.8))
                .cornerRadius(3)
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                    AxisValueLabel()
                        .font(.caption2)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text("$\(Int(amount))").font(.caption2)
                        }
                    }
                    AxisGridLine()
                }
            }
            .frame(height: 180)
        }
    }

    @ViewBuilder
    private func alertBlock(_ model: Model) -> some View {
        Card(title: L.s("page.alerts"), detail: L.s("alerts.detail")) {
            ForEach(model.alerts.prefix(2)) { alert in
                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(tone(alert.tone))
                        .frame(width: 7, height: 7)
                        .padding(.top, 6)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(alert.title())
                            .font(.subheadline.weight(.medium))
                        Text(alert.body())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if model.alerts.count > 2 {
                ActionRow(title: L.s("seeAll"), detail: nil) { showAlerts = true }
            }
        }
    }

    private func tone(_ tone: AlertTone) -> Color {
        switch tone {
        case .saving: return Palette.saved
        case .cost: return Palette.cost
        case .info: return .secondary
        }
    }
}
