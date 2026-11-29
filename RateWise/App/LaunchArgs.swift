import Foundation

/// Switches read from the command line, used only by the screenshot job in CI.
///
/// `simctl` can launch an app but cannot tap it, so the App Store screenshots are taken by launching
/// the app once per tab with the tab named on the command line. Nothing here runs unless the argument
/// is present, so a TestFlight or App Store launch behaves exactly as before.
enum LaunchArgs {
    private static let arguments = ProcessInfo.processInfo.arguments

    private static func value(_ key: String) -> String? {
        let prefix = "--rawise-\(key)="
        return arguments.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
    }

    /// Which tab to open on launch. Defaults to the overview.
    static var initialPage: AppPage {
        guard let raw = value("tab") else { return .overview }
        return AppPage(rawValue: raw) ?? .overview
    }

    /// Clears the first-launch disclaimer, which a real user clears by tapping it.
    static var acknowledgesLegal: Bool {
        arguments.contains("--rawise-ack-legal")
    }

    /// Takes the screenshots against the paid tier, so the "add a home" affordance is not a paywall.
    static var forcesPro: Bool {
        arguments.contains("--rawise-pro")
    }

    /// Forces a language, so the same device can produce an English and a Chinese set.
    static var language: String? {
        value("lang")
    }

    /// Opens the paywall, whose screenshot App Store Connect asks for next to the in-app purchase.
    static var showsPaywall: Bool {
        arguments.contains("--rawise-paywall")
    }
}
