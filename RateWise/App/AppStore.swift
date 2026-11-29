import Foundation
import Observation

enum AppConfig {
    /// Derived, never typed: an in-app purchase identifier that drifts from the bundle one fails at
    /// purchase time, on the device, where it is hardest to see. Register `<bundle id>.pro` in
    /// App Store Connect and this matches by construction.
    static let proProductId = "\(Bundle.main.bundleIdentifier ?? "com.acanxp.ratewise").pro"
    static let proPriceLabel = "$19.99"
    /// How many homes the free tier keeps apart.
    static let freeHomeLimit = 1
}

enum Status {
    case loading, connected, error
}

let defaultProfile = HomeProfile(
    ev: true,
    evMilesPerYear: 12000,
    evKwhPerNight: 8.2,
    chargeStartHour: 19,
    chargerKw: 7.2,
    heatPump: true
)

/// A home the user adds starts empty: assuming a second car would be inventing usage it does not have.
let newHomeProfile = HomeProfile(
    ev: false,
    evMilesPerYear: 12000,
    evKwhPerNight: 8.2,
    chargeStartHour: 0,
    chargerKw: 7.2,
    heatPump: false
)

private struct PersistedState: Codable {
    var homes: [Home]
    var activeHomeId: String
    var lang: String
    var legalAcknowledged: Bool
}

@MainActor
@Observable
final class AppState {
    var page: AppPage = .overview
    var lang: String = "en" {
        didSet { L.lang = lang }
    }
    var homes: [Home] = []
    var activeHomeId: String = ""
    var status: Status = .connected

    /// Set when a tap needs the paid tier. The sheet reads it and clears it.
    var showPaywall = false
    /// Set from Settings, where the picker is a row rather than a toolbar button.
    var showLanguageSheet = false
    var paywallReason: String = ""
    var legalAcknowledged = false

    /// Rebuilt whenever the active home's profile, plan or data changes.
    var model: Model

    var purchases = PurchaseManager()

    private var saveTask: Task<Void, Never>?

    /// Models for the homes that are not on screen as the active one. Outside observation: filling this
    /// during a render must not itself trigger another render.
    @ObservationIgnored private var otherModels: [String: Model] = [:]

    // MARK: - Lifecycle

    init() {
        let first = Home(
            id: "home-1",
            label: "",
            profile: defaultProfile,
            currentPlanId: "e1",
            data: .sample
        )
        homes = [first]
        activeHomeId = first.id
        let detected = LanguagePicker.detectPreferred()
        lang = detected
        L.lang = detected
        model = buildModel(profile: first.profile, currentPlanId: first.currentPlanId, data: first.data)
        loadPersisted()

        // Screenshot-only switches; absent from a normal launch.
        if LaunchArgs.acknowledgesLegal { legalAcknowledged = true }
        if let forced = LaunchArgs.language, Languages.all.contains(where: { $0.id == forced }) {
            lang = forced
        }
        if LaunchArgs.forcesPro { purchases.isPro = true }
    }

    var activeHome: Home {
        homes.first { $0.id == activeHomeId } ?? homes[0]
    }

    /// The model for a home, computed once per change rather than once per redraw.
    func model(for home: Home) -> Model {
        if home.id == activeHomeId { return model }
        if let cached = otherModels[home.id] { return cached }
        let built = buildModel(profile: home.profile, currentPlanId: home.currentPlanId, data: home.data)
        otherModels[home.id] = built
        return built
    }

    var profile: HomeProfile { activeHome.profile }
    var currentPlanId: String { activeHome.currentPlanId }
    var dataSource: DataSource { activeHome.data }
    var homeLabel: String {
        let label = activeHome.label
        return label.isEmpty ? L.f("homes.defaultName", ["n": String((homes.firstIndex { $0.id == activeHomeId } ?? 0) + 1)]) : label
    }

    var canAddHome: Bool {
        purchases.isPro || homes.count < AppConfig.freeHomeLimit
    }

    // MARK: - Editing

    func setProfile(_ patch: (inout HomeProfile) -> Void) {
        var home = activeHome
        patch(&home.profile)
        replace(home)
    }

    func setCurrentPlanId(_ id: String) {
        var home = activeHome
        home.currentPlanId = id
        replace(home)
    }

    func setDataSource(_ data: DataSource) {
        var home = activeHome
        home.data = data
        replace(home)
    }

    func setLabel(_ label: String, for id: String) {
        guard let index = homes.firstIndex(where: { $0.id == id }) else { return }
        homes[index].label = label
        if id == activeHomeId { scheduleSave() }
    }

    func selectHome(_ id: String) {
        guard homes.contains(where: { $0.id == id }) else { return }
        activeHomeId = id
        // Switching back to a home visited earlier should not recompute it.
        if let cached = otherModels.removeValue(forKey: id) {
            model = cached
        } else {
            rebuild()
        }
        scheduleSave()
    }

    /// Returns false when the free tier is used up; the caller shows the paywall.
    @discardableResult
    func addHome(_ label: String) -> Bool {
        if !canAddHome {
            paywallReason = L.s("paywall.limit")
            showPaywall = true
            return false
        }
        let home = Home(
            id: "home-\(Int(Date().timeIntervalSince1970 * 1000))",
            label: label,
            profile: newHomeProfile,
            currentPlanId: "e1",
            data: .sample
        )
        homes.append(home)
        activeHomeId = home.id
        rebuild()
        scheduleSave()
        return true
    }

    func removeHome(_ id: String) {
        guard homes.count > 1, let index = homes.firstIndex(where: { $0.id == id }) else { return }
        homes.remove(at: index)
        otherModels.removeValue(forKey: id)
        if activeHomeId == id {
            activeHomeId = homes[0].id
        }
        rebuild()
        scheduleSave()
    }

    func setLang(_ next: String) {
        lang = next
        scheduleSave()
    }

    func acknowledgeLegal() {
        legalAcknowledged = true
        scheduleSave()
    }

    private func replace(_ home: Home) {
        guard let index = homes.firstIndex(where: { $0.id == home.id }) else { return }
        homes[index] = home
        otherModels.removeValue(forKey: home.id)
        rebuild()
        scheduleSave()
    }

    private func rebuild() {
        model = buildModel(profile: profile, currentPlanId: currentPlanId, data: dataSource)
    }

    // MARK: - Storage

    private var stateURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = base.appendingPathComponent("Rawise", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("state.json")
    }

    /// A profile is edited a few times a second while a stepper is held; the write can wait for the pause.
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            if Task.isCancelled { return }
            self?.saveNow()
        }
    }

    private func saveNow() {
        let snapshot = PersistedState(
            homes: homes,
            activeHomeId: activeHomeId,
            lang: lang,
            legalAcknowledged: legalAcknowledged
        )
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: stateURL, options: .atomic)
        } catch {
            // A failed write loses the last edit, not the app.
            status = .error
        }
    }

    private func loadPersisted() {
        guard let data = try? Data(contentsOf: stateURL),
              let saved = try? JSONDecoder().decode(PersistedState.self, from: data),
              !saved.homes.isEmpty else { return }

        homes = saved.homes
        otherModels.removeAll()
        activeHomeId = saved.homes.contains(where: { $0.id == saved.activeHomeId })
            ? saved.activeHomeId
            : saved.homes[0].id
        legalAcknowledged = saved.legalAcknowledged
        if Languages.all.contains(where: { $0.id == saved.lang }) {
            lang = saved.lang
        }
        rebuild()
    }
}
