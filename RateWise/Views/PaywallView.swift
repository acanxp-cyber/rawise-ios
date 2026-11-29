import SwiftUI

struct PaywallView: View {
    @Environment(AppState.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var purchases: PurchaseManager { store.purchases }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 8) {
                        Image(systemName: "house.badge.checkmark")
                            .font(.system(size: 34, weight: .light))
                            .foregroundStyle(Palette.accent)
                        Text(L.s("paywall.title"))
                            .font(.title2.weight(.bold))
                        Text(store.paywallReason.isEmpty ? L.s("paywall.limit") : store.paywallReason)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 12)

                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(purchases.priceLabel)
                                .font(.system(size: 40, weight: .bold, design: .rounded))
                                .monospacedDigit()
                            Text(L.s("paywall.once"))
                                .font(.footnote)
                                .foregroundStyle(.secondary)

                            Divider()

                            ForEach(["pricing.pro.line1", "pricing.pro.line2", "pricing.pro.line3", "pricing.pro.line4"], id: \.self) { key in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Palette.accent)
                                        .font(.footnote)
                                        .padding(.top, 2)
                                    Text(L.s(key))
                                        .font(.subheadline)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }

                    Button {
                        Task {
                            if await purchases.purchase() {
                                dismiss()
                            }
                        }
                    } label: {
                        Group {
                            if purchases.busy {
                                ProgressView()
                            } else {
                                Text(L.f("paywall.buy", ["price": purchases.priceLabel]))
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(purchases.busy)

                    Button(L.s("paywall.restore")) {
                        Task { await purchases.restore() }
                    }
                    .font(.footnote)
                    .disabled(purchases.busy)

                    if let message = purchases.message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(Palette.cost)
                            .multilineTextAlignment(.center)
                    }

                    Text(L.s("pricing.note"))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .padding(16)
            }
            .background(Palette.group)
            .navigationTitle(L.s("paywall.title"))
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.s("paywall.later")) { dismiss() }
                }
            }
        }
        .fullSheet()
    }
}
