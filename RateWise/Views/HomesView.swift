import SwiftUI

struct HomesView: View {
    @Environment(AppState.self) private var store
    @State private var draft = ""
    @State private var pendingRemoval: String?
    /// Names being typed. Committing on every keystroke would rebuild the field under the cursor.
    @State private var labels: [String: String] = [:]

    var body: some View {
        content
            .background(Palette.group)
            .navigationTitle(L.s("page.homes"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    LanguageButton()
                }
            }
            .confirmationDialog(
                L.s("homes.removeBody"),
                isPresented: removalBinding,
                titleVisibility: .visible
            ) {
                removalActions
            }
    }

    /// Split out of `body` on purpose: one view expression this large times out the type checker.
    private var content: some View {
        ScrollView {
            VStack(spacing: 14) {
                totals

                ForEach(store.homes) { home in
                    card(home, position: position(of: home))
                }

                addCard

                if !store.purchases.isPro {
                    NoteText(text: L.s("homes.proLimit"))
                }
            }
            .padding(16)
        }
    }

    private var removalBinding: Binding<Bool> {
        Binding(
            get: { pendingRemoval != nil },
            set: { isPresented in if !isPresented { pendingRemoval = nil } }
        )
    }

    @ViewBuilder
    private var removalActions: some View {
        Button(L.s("homes.remove"), role: .destructive) {
            if let id = pendingRemoval {
                store.removeHome(id)
                labels[id] = nil
            }
            pendingRemoval = nil
        }
        Button(L.s("common.close"), role: .cancel) { pendingRemoval = nil }
    }

    private func position(of home: Home) -> Int {
        (store.homes.firstIndex { $0.id == home.id } ?? 0) + 1
    }

    private var totals: some View {
        let entries = store.homes.map { home in
            (home, store.model(for: home))
        }
        let currentTotal = entries.reduce(0.0) { $0 + $1.1.current.annual }
        let bestTotal = entries.reduce(0.0) { sum, entry in
            let model = entry.1
            return sum + (model.best.needsOvernightCharging
                ? (model.overnightCosts[model.best.planId]?.annual ?? model.best.annual)
                : model.best.annual)
        }

        return Card(title: L.f("homes.total", ["n": String(store.homes.count)])) {
            HStack(spacing: 16) {
                smallStat(L.s("overview.payToday"), Fmt.money(currentTotal / 12))
                smallStat(L.s("overview.lowest"), Fmt.money(bestTotal / 12), Palette.saved)
                smallStat(L.s("overview.save"), Fmt.money(max(0, currentTotal - bestTotal)), Palette.saved)
            }
        }
    }

    private func smallStat(_ label: String, _ value: String, _ tint: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.headline).foregroundStyle(tint).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func card(_ home: Home, position: Int) -> some View {
        let model = store.model(for: home)
        let isActive = home.id == store.activeHomeId
        let bestPlan = plan(model.best.planId)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField(
                    L.f("homes.defaultName", ["n": String(position)]),
                    text: Binding(
                        get: { labels[home.id] ?? home.label },
                        set: { labels[home.id] = $0 }
                    )
                )
                .font(.headline)
                .textFieldStyle(.plain)
                .submitLabel(.done)
                .onSubmit { commit(home) }

                if isActive { Badge(text: L.s("homes.thisOne")) }
            }

            HStack(alignment: .bottom, spacing: 18) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(L.s("homes.plan")).font(.caption2).foregroundStyle(.secondary)
                    Text(plan(home.currentPlanId).name).font(.subheadline.weight(.medium))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(L.s("overview.payToday")).font(.caption2).foregroundStyle(.secondary)
                    Text(Fmt.money(model.current.annual / 12)).font(.subheadline.weight(.semibold)).monospacedDigit()
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(L.s("homes.best")).font(.caption2).foregroundStyle(.secondary)
                    Text(Fmt.money(model.best.annual / 12))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.saved)
                        .monospacedDigit()
                    Text(bestPlan.name).font(.caption2).foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 12) {
                if !isActive {
                    Button(L.s("homes.switch")) {
                        commit(home)
                        store.selectHome(home.id)
                    }
                    .buttonStyle(.bordered)
                    .font(.footnote)
                }
                Button(L.s("homes.remove"), role: .destructive) { pendingRemoval = home.id }
                    .buttonStyle(.borderless)
                    .font(.footnote)
                    .disabled(store.homes.count <= 1)
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .leading) {
            if isActive {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Palette.accent)
                    .frame(width: 3)
                    .padding(.vertical, 14)
            }
        }
    }

    private func commit(_ home: Home) {
        guard let typed = labels[home.id] else { return }
        store.setLabel(typed.trimmingCharacters(in: .whitespacesAndNewlines), for: home.id)
        labels[home.id] = nil
    }

    private var addCard: some View {
        Card(title: L.s("homes.add"), detail: L.s("homes.addHint")) {
            VStack(alignment: .leading, spacing: 10) {
                TextField(L.s("homes.labelPlaceholder"), text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.done)
                    .onSubmit(add)

                Button(action: add) {
                    Text(L.s("homes.add")).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func add() {
        let label = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if store.addHome(label) {
            draft = ""
        }
    }
}
