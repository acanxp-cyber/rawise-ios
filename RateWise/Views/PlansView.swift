import SwiftUI

struct PlansView: View {
    @Environment(AppState.self) private var store

    var body: some View {
        let model = store.model
        ScrollView {
            VStack(spacing: 12) {
                NoteText(text: L.s("plans.detail"))

                ForEach(plans) { candidate in
                    card(candidate, model)
                }

                scheduleCard(model)
                NoteText(text: L.s("rates.note"))
            }
            .padding(16)
        }
        .background(Palette.group)
        .navigationTitle(L.s("page.plans"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                LanguageButton()
            }
        }
    }

    private func card(_ candidate: Plan, _ model: Model) -> some View {
        let open = model.open[candidate.id] ?? true
        let isCurrent = candidate.id == model.currentPlanId
        let asIs = model.costs[candidate.id] ?? PlanCost.fresh()
        let overnight = model.overnightCosts[candidate.id] ?? asIs
        let delta = asIs.annual - model.current.annual
        let hasEv = store.profile.ev

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(candidate.name)
                    .font(.headline)
                    .foregroundStyle(open ? .primary : .secondary)
                if isCurrent { Badge(text: L.s("common.current")) }
                if !open {
                    Badge(text: candidate.requires?.contains(.ev) == true && candidate.requires?.contains(.heatPump) == true
                          ? L.s("plans.needsEvOrHeat")
                          : L.s("plans.needsEv"), tone: .secondary)
                }
                Spacer(minLength: 0)
            }

            Text(L.s(candidate.summaryKey))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if open {
                HStack(alignment: .bottom, spacing: 18) {
                    priceBlock(
                        label: hasEv ? L.s("common.asThingsStand") : L.s("common.plan"),
                        value: asIs.annual / 12
                    )
                    if hasEv {
                        priceBlock(label: L.s("common.overnight"), value: overnight.annual / 12)
                    }
                    Spacer(minLength: 0)
                    if !isCurrent, abs(delta / 12) >= 1 {
                        // Cents, not whole dollars: E-TOU-C and E-1 both print "$334" once rounded, so a
                        // whole-dollar badge would claim "$1 more" beside two identical figures.
                        Text(verbatim: delta < 0
                             ? L.f("common.less", ["v": Fmt.moneyCents(-delta / 12)])
                             : L.f("common.more", ["v": Fmt.moneyCents(delta / 12)]))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(delta < 0 ? Palette.saved : Palette.cost)
                            .monospacedDigit()
                    }
                }

                if !isCurrent {
                    Button {
                        store.setCurrentPlanId(candidate.id)
                    } label: {
                        Text(L.f("common.switchTo", ["plan": candidate.name]))
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                } else {
                    Text(L.s("plans.thisIsCurrent"))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .leading) {
            if isCurrent {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Palette.accent)
                    .frame(width: 3)
                    .padding(.vertical, 14)
            }
        }
    }

    private func priceBlock(label: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(Fmt.money(value))
                .font(.title3.weight(.semibold))
                .monospacedDigit()
        }
    }

    @ViewBuilder
    private func scheduleCard(_ model: Model) -> some View {
        let currentPlan = plan(model.currentPlanId)

        if currentPlan.seasons.isEmpty {
            Card(title: L.s("plans.howPriced"), detail: L.s(currentPlan.summaryKey)) {
                EmptyView()
            }
        } else {
            Card(title: L.s("plans.howPriced"), detail: nil) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(currentPlan.seasons, id: \.self) { season in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(Fmt.monthsLabel(season.months))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            row(L.s("plans.peak"), Fmt.hoursLabel(season.peak), cents(season.rates.peak), Palette.cost)
                            if !season.partial.isEmpty {
                                ForEach(season.partial, id: \.self) { window in
                                    row(L.s("plans.partial"), Fmt.hoursLabel(window), cents(season.rates.partial), .primary)
                                }
                            }
                            row(L.s("plans.offpeak"), L.s("plans.restOfDay"), cents(season.rates.offpeak), Palette.saved)

                            if let weekend = season.weekend {
                                Text(weekend.peak.start == weekend.peak.end
                                     ? L.s("plans.weekendOff")
                                     : L.f("plans.weekendPeak", ["a": Fmt.hoursLabel(weekend.peak)]))
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }

                    if let credit = currentPlan.baselineCredit {
                        Text(L.f("plans.credit", [
                            "a": Fmt.wholeNumber(currentPlan.baselineKwhPerDay ?? 0),
                            "b": Fmt.wholeNumber(currentPlan.baselineWinterKwhPerDay ?? 0),
                            "v": cents(credit),
                        ]))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func row(_ label: String, _ window: String, _ price: String, _ tint: Color) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.subheadline)
                .frame(width: 84, alignment: .leading)
            Text(window)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(price)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(tint)
                .monospacedDigit()
        }
    }
}
