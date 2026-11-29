import SwiftUI

struct AlertsView: View {
    @Environment(AppState.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    NoteText(text: L.s("alerts.detail"))

                    ForEach(store.model.alerts) { alert in
                        HStack(alignment: .top, spacing: 12) {
                            Circle()
                                .fill(tone(alert.tone))
                                .frame(width: 8, height: 8)
                                .padding(.top, 6)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(alert.title())
                                    .font(.subheadline.weight(.semibold))
                                Text(alert.body())
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .padding(16)
            }
            .background(Palette.group)
            .navigationTitle(L.s("page.alerts"))
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.s("common.close")) { dismiss() }
                }
            }
        }
        .fullSheet()
    }

    private func tone(_ tone: AlertTone) -> Color {
        switch tone {
        case .saving: return Palette.saved
        case .cost: return Palette.cost
        case .info: return .secondary
        }
    }
}
