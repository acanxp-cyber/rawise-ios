import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var store
    @State private var showData = false
    @State private var showPricing = false
    @State private var showLegal = false

    private var profile: HomeProfile { store.profile }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                homeCard
                driversCard
                langCard
                dataCard
                aboutCard
                footer
            }
            .padding(16)
        }
        .background(Palette.group)
        .navigationTitle(L.s("page.settings"))
        .sheet(isPresented: $showData) { NavigationStack { DataView() } }
        .sheet(isPresented: $showPricing) { PricingView() }
        .sheet(isPresented: $showLegal) { LegalView() }
    }

    private var homeCard: some View {
        Card(title: L.s("homes.label"), detail: store.homeLabel) {
            VStack(alignment: .leading, spacing: 8) {
                KeyValueRow(key: L.s("settings.utility"), value: Utility.short)
                KeyValueRow(key: L.s("settings.address"), value: "\(Utility.city) \(Utility.zip)")
                KeyValueRow(key: L.s("common.currentPlan"), value: plan(store.currentPlanId).name)
            }
        }
    }

    private var driversCard: some View {
        Card(title: L.s("settings.drivers.title"), detail: L.s("settings.drivers.detail")) {
            VStack(alignment: .leading, spacing: 14) {
                Toggle(isOn: Binding(
                    get: { profile.ev },
                    set: { value in store.setProfile { $0.ev = value } }
                )) {
                    Text(L.s("settings.ev")).font(.subheadline)
                }

                if profile.ev {
                    HStack {
                        Text(L.s("settings.miles")).font(.subheadline)
                        Spacer()
                        Text(Fmt.wholeNumber(profile.evMilesPerYear)).monospacedDigit().font(.subheadline)
                        Stepper("") {
                            store.setProfile { $0.evMilesPerYear = min(60000, $0.evMilesPerYear + 1000) }
                        } onDecrement: {
                            store.setProfile { $0.evMilesPerYear = max(1000, $0.evMilesPerYear - 1000) }
                        }
                        .labelsHidden()
                    }

                    HStack {
                        Text(L.s("settings.evKwhPerNight")).font(.subheadline)
                        Spacer()
                        Text(verbatim: String(format: "%.1f", profile.evKwhPerNight)).monospacedDigit().font(.subheadline)
                        Stepper("") {
                            store.setProfile { $0.evKwhPerNight = min(40, $0.evKwhPerNight + 0.5) }
                        } onDecrement: {
                            store.setProfile { $0.evKwhPerNight = max(1, $0.evKwhPerNight - 0.5) }
                        }
                        .labelsHidden()
                    }

                    Text(L.s("settings.evKwhHint"))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)

                    HStack {
                        Text(L.s("settings.chargeStart")).font(.subheadline)
                        Spacer()
                        Picker(L.s("settings.chargeAria"), selection: Binding(
                            get: { profile.chargeStartHour },
                            set: { hour in store.setProfile { $0.chargeStartHour = hour } }
                        )) {
                            ForEach(0..<24, id: \.self) { hour in
                                Text(Fmt.hourLabel(hour)).tag(hour)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }

                    HStack {
                        Text(L.s("settings.charger")).font(.subheadline)
                        Spacer()
                        Picker("", selection: Binding(
                            get: { profile.chargerKw },
                            set: { kw in store.setProfile { $0.chargerKw = kw } }
                        )) {
                            ForEach([3.3, 6.6, 7.2, 9.6, 11.5], id: \.self) { kw in
                                Text(verbatim: String(format: "%.1f kW", kw)).tag(kw)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                }

                Divider()

                Toggle(isOn: Binding(
                    get: { profile.heatPump },
                    set: { value in store.setProfile { $0.heatPump = value } }
                )) {
                    Text(L.s("settings.heat")).font(.subheadline)
                }
            }
        }
    }

    private var langCard: some View {
        Card(title: L.s("lang.label"), detail: L.s("settings.lang.detail")) {
            ActionRow(
                title: LanguagePicker.meta(store.lang).label,
                detail: L.s("lang.pick")
            ) {
                // The picker lives in the toolbar everywhere else; here it needs a visible row.
                store.showLanguageSheet = true
            }
            .sheet(isPresented: Binding(
                get: { store.showLanguageSheet },
                set: { store.showLanguageSheet = $0 }
            )) {
                LanguageSheet()
            }
        }
    }

    private var dataCard: some View {
        Card(title: L.s("settings.data"), detail: nil) {
            VStack(alignment: .leading, spacing: 10) {
                KeyValueRow(key: L.s("data.source.label"), value: store.dataSource.kind == .sample
                            ? L.s("data.source.sample")
                            : store.model.data.fileName ?? L.s("data.source.manual"))
                ActionRow(title: L.s("settings.dataManage")) { showData = true }
            }
        }
    }

    private var aboutCard: some View {
        Card(title: L.s("page.pricing"), detail: nil) {
            VStack(alignment: .leading, spacing: 10) {
                ActionRow(title: L.s("pricing.pro.name"), detail: L.s("pricing.pro.period")) { showPricing = true }
                Divider()
                ActionRow(title: L.s("settings.legal"), detail: L.s("settings.legalDetail")) { showLegal = true }
                Divider()
                Text(L.s("rates.note"))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("RateWise")
                .font(.footnote.weight(.semibold))
            Text(L.s("sidebar.foot"))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 6)
    }
}
