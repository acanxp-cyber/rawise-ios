import SwiftUI

@main
struct RawiseApp: App {
    @State private var store = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .task {
                    await store.purchases.load()
                }
        }
        #if os(macOS)
        .defaultSize(width: 1040, height: 760)
        .windowResizability(.contentMinSize)
        #endif
    }
}

struct RootView: View {
    @Environment(AppState.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var tab: AppPage = LaunchArgs.initialPage
    @State private var showPricing = false

    var body: some View {
        @Bindable var store = store

        Group {
            #if os(macOS)
            split
            #else
            if sizeClass == .regular {
                split
            } else {
                compact
            }
            #endif
        }
        // Rebuilding on a language change is the one reliable way to make every screen, including the
        // tab labels, read the new table; switching language is rare enough to pay for it.
        .id(store.lang)
        .tint(Palette.accent)
        .task {
            if LaunchArgs.showsPaywall { store.showPaywall = true }
        }
        .sheet(isPresented: $store.showPaywall) {
            PaywallView()
        }
    }

    // MARK: - iPhone

    private var compact: some View {
        TabView(selection: $tab) {
            NavigationStack { OverviewView() }
                .tabItem { Label(L.s("page.overview"), systemImage: "gauge.with.needle") }
                .tag(AppPage.overview)

            NavigationStack { HomesView() }
                .tabItem { Label(L.s("page.homes"), systemImage: "house") }
                .tag(AppPage.homes)

            NavigationStack { PlansView() }
                .tabItem { Label(L.s("page.plans"), systemImage: "list.bullet.rectangle") }
                .tag(AppPage.plans)

            NavigationStack { DataView() }
                .tabItem { Label(L.s("page.data"), systemImage: "square.and.arrow.down") }
                .tag(AppPage.data)

            NavigationStack { SettingsView() }
                .tabItem { Label(L.s("page.settings"), systemImage: "slider.horizontal.3") }
                .tag(AppPage.settings)
        }
    }

    // MARK: - iPad and Mac

    private var split: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Rawise")
                    .font(.title3.weight(.bold))
                    .padding(.horizontal, 16)
                    .padding(.top, 18)
                    .padding(.bottom, 10)

                ForEach(AppPage.tabs) { page in
                    Button {
                        tab = page
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: icon(page)).frame(width: 20)
                            Text(L.s(page.titleKey))
                            Spacer(minLength: 0)
                        }
                        .font(.subheadline.weight(tab == page ? .semibold : .regular))
                        .foregroundStyle(tab == page ? Palette.accent : .primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            tab == page ? Palette.accent.opacity(0.1) : .clear,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 6)
                }

                Spacer(minLength: 8)

                Button {
                    showPricing = true
                } label: {
                    Label(L.s("page.pricing"), systemImage: "tag")
                        .font(.footnote)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
                .sheet(isPresented: $showPricing) { PricingView() }

                Text(L.s("sidebar.foot"))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
            }
            .frame(width: 220)
            .background(Palette.card)

            Divider()

            NavigationStack {
                Group {
                    switch tab {
                    case .overview: OverviewView()
                    case .homes: HomesView()
                    case .plans: PlansView()
                    case .data: DataView()
                    default: SettingsView()
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .background(Palette.group)
    }


    private func icon(_ page: AppPage) -> String {
        switch page {
        case .overview: return "gauge.with.needle"
        case .homes: return "house"
        case .plans: return "list.bullet.rectangle"
        case .data: return "square.and.arrow.down"
        case .settings: return "slider.horizontal.3"
        default: return "circle"
        }
    }
}
