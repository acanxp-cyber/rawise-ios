import SwiftUI

struct LegalView: View {
    @Environment(\.dismiss) private var dismiss

    private let sections = [
        "legal.notAdvice",
        "legal.unofficial",
        "legal.estimate",
        "legal.rates",
        "legal.privacy",
        "legal.liability",
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(L.s("legal.intro"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(sections, id: \.self) { section in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(L.s("\(section).title"))
                                .font(.headline)
                            Text(L.s(section + ".body"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Text(L.s("legal.updated"))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .padding(16)
            }
            .background(Palette.group)
            .navigationTitle(L.s("legal.title"))
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.s("common.close")) { dismiss() }
                }
            }
        }
        .fullSheet()
    }
}

struct PricingView: View {
    @Environment(AppState.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var showPaywall = false

    private var purchases: PurchaseManager { store.purchases }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Text(L.s("pricing.lede"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)

                    tier(
                        name: L.s("pricing.free.name"),
                        price: L.s("pricing.free.price"),
                        period: L.s("pricing.free.period"),
                        lines: ["pricing.free.line1", "pricing.free.line2", "pricing.free.line3", "pricing.free.line4"],
                        cta: L.s("pricing.ctaFree"),
                        highlighted: false
                    )

                    tier(
                        name: L.s("pricing.pro.name"),
                        price: purchases.priceLabel,
                        period: L.s("pricing.pro.period"),
                        lines: ["pricing.pro.line1", "pricing.pro.line2", "pricing.pro.line3", "pricing.pro.line4"],
                        cta: purchases.isPro ? L.s("paywall.thanks") : L.s("pricing.ctaPro"),
                        highlighted: true
                    )

                    Card(title: L.s("pricing.basis.title"), detail: L.s("pricing.basis.body")) {
                        EmptyView()
                    }

                    Text(L.s("pricing.note"))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .padding(16)
            }
            .background(Palette.group)
            .navigationTitle(L.s("page.pricing"))
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.s("common.close")) { dismiss() }
                }
            }
            .sheet(isPresented: $showPaywall) { PaywallView() }
        }
        .fullSheet()
    }

    private func tier(
        name: String,
        price: String,
        period: String,
        lines: [String],
        cta: String,
        highlighted: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(name)
                    .font(.headline)
                Spacer()
                Text(price)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(highlighted ? Palette.accent : .primary)
            }

            Text(period)
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            ForEach(lines, id: \.self) { key in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: highlighted ? "checkmark.circle.fill" : "circle")
                        .font(.caption)
                        .foregroundStyle(highlighted ? Palette.accent : Color.secondary)
                        .padding(.top, 2)
                    Text(L.s(key))
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if highlighted && !purchases.isPro {
                Button {
                    showPaywall = true
                } label: {
                    Text(cta).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else {
                Text(cta)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(highlighted ? Palette.accent.opacity(0.4) : .clear, lineWidth: 1.5)
        )
    }
}
