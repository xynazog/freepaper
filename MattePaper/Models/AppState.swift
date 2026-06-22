import SwiftUI
import AppKit
import CoreLocation
import ServiceManagement

/// Central app state and orchestrator. Holds user settings (persisted to
/// `UserDefaults`), owns the overlay + automation collaborators, and registers
/// the global toggle hotkey.
///
/// Visibility is modeled as the master toggle plus a set of automatic
/// **suppression gates** (snooze, battery, schedule). The overlay is shown only
/// when the master toggle is on AND no gate is suppressing it. The master toggle
/// always wins — automation never force-enables against the user's choice.
@MainActor
final class AppState: ObservableObject {

    static let intensityRange: ClosedRange<Double> = 0.15...0.30
    static let snoozeOptions: [Int] = [5, 15, 30]   // minutes

    // MARK: - Core settings

    @Published var isEnabled: Bool {
        didSet { defaults.set(isEnabled, forKey: Keys.isEnabled); applyState() }
    }
    @Published var selectedTexture: TextureKind {
        didSet { defaults.set(selectedTexture.rawValue, forKey: Keys.texture); applyState() }
    }
    @Published var intensity: Double {
        didSet {
            let clamped = intensity.clamped(to: Self.intensityRange)
            if clamped != intensity { intensity = clamped; return }
            defaults.set(intensity, forKey: Keys.intensity)
            applyState()
        }
    }

    // MARK: - Automation settings

    @Published var pauseOnBattery: Bool {
        didSet { defaults.set(pauseOnBattery, forKey: Keys.pauseOnBattery); applyState() }
    }
    @Published var launchAtLogin: Bool {
        didSet {
            defaults.set(launchAtLogin, forKey: Keys.launchAtLogin)
            LoginItem.setEnabled(launchAtLogin)
        }
    }
    @Published var scheduleMode: ScheduleMode {
        didSet { defaults.set(scheduleMode.rawValue, forKey: Keys.scheduleMode); scheduleModeChanged() }
    }
    @Published var customOnMinutes: Int {
        didSet { defaults.set(customOnMinutes, forKey: Keys.customOn); applyState() }
    }
    @Published var customOffMinutes: Int {
        didSet { defaults.set(customOffMinutes, forKey: Keys.customOff); applyState() }
    }
    @Published var solarDuringDay: Bool {
        didSet { defaults.set(solarDuringDay, forKey: Keys.solarDay); applyState() }
    }
    /// Optional manual coordinate used when CoreLocation is unavailable/denied.
    @Published var manualLatitude: Double? {
        didSet { defaults.setOptional(manualLatitude, forKey: Keys.manualLat); applyState() }
    }
    @Published var manualLongitude: Double? {
        didSet { defaults.setOptional(manualLongitude, forKey: Keys.manualLon); applyState() }
    }

    /// Bundle IDs of apps that auto-hide the overlay when frontmost.
    @Published var excludedBundleIDs: [String] {
        didSet { defaults.set(excludedBundleIDs, forKey: Keys.excluded); applyState() }
    }

    /// Display keys (see `DisplayCatalog`) the user has turned the overlay off on.
    @Published var disabledDisplayKeys: Set<String> {
        didSet { defaults.set(Array(disabledDisplayKeys), forKey: Keys.disabledDisplays); applyState() }
    }

    // MARK: - Runtime (not persisted directly)

    /// When set in the future, the overlay is snoozed until this moment.
    @Published private(set) var snoozeUntil: Date?

    // MARK: - Collaborators

    private let overlay = OverlayController()
    private var hotKey: GlobalHotKey?
    private let power = PowerMonitor()
    private let frontmost = FrontmostAppMonitor()
    let location = LocationProvider()
    private let defaults = UserDefaults.standard

    private var snoozeTimer: Timer?
    private var scheduleTimer: Timer?

    // MARK: - Init

    init() {
        defaults.register(defaults: [
            Keys.isEnabled: true,
            Keys.texture: TextureKind.classicMatte.rawValue,
            Keys.intensity: 0.20,
            Keys.pauseOnBattery: false,
            Keys.launchAtLogin: false,
            Keys.scheduleMode: ScheduleMode.off.rawValue,
            Keys.customOn: 18 * 60,   // 18:00
            Keys.customOff: 7 * 60,   // 07:00
            Keys.solarDay: false      // on at night by default
        ])

        isEnabled = defaults.bool(forKey: Keys.isEnabled)
        selectedTexture = TextureKind(rawValue: defaults.string(forKey: Keys.texture) ?? "") ?? .classicMatte
        intensity = defaults.double(forKey: Keys.intensity).clamped(to: Self.intensityRange)
        pauseOnBattery = defaults.bool(forKey: Keys.pauseOnBattery)
        launchAtLogin = defaults.bool(forKey: Keys.launchAtLogin)
        scheduleMode = ScheduleMode(rawValue: defaults.string(forKey: Keys.scheduleMode) ?? "") ?? .off
        customOnMinutes = defaults.integer(forKey: Keys.customOn)
        customOffMinutes = defaults.integer(forKey: Keys.customOff)
        solarDuringDay = defaults.bool(forKey: Keys.solarDay)
        manualLatitude = defaults.optionalDouble(forKey: Keys.manualLat)
        manualLongitude = defaults.optionalDouble(forKey: Keys.manualLon)
        excludedBundleIDs = defaults.stringArray(forKey: Keys.excluded) ?? []
        disabledDisplayKeys = Set(defaults.stringArray(forKey: Keys.disabledDisplays) ?? [])
        snoozeUntil = defaults.object(forKey: Keys.snoozeUntil) as? Date

        registerHotKey()

        // Battery monitoring is event-driven; keep it always running so
        // `isOnBattery` is current (only acted on when pauseOnBattery is set).
        power.onChange = { [weak self] in self?.applyState() }
        power.start()

        // Frontmost-app monitoring drives the exclusion list.
        frontmost.onChange = { [weak self] _ in self?.applyState() }
        frontmost.start()

        location.onChange = { [weak self] in self?.applyState() }

        // Rebuild/refresh when displays are added or removed.
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)

        // Restore a snooze that hasn't elapsed yet; otherwise clear it.
        if let until = snoozeUntil, until > Date() {
            scheduleSnoozeTimer(until: until)
        } else {
            snoozeUntil = nil
            defaults.removeObject(forKey: Keys.snoozeUntil)
        }

        // Keep login-item registration in sync with the stored preference.
        LoginItem.syncFromSystem(into: self)

        scheduleModeChanged()   // starts the schedule timer / requests location if needed
        applyState()
    }

    // MARK: - Actions

    func toggle() { isEnabled.toggle() }

    func select(_ kind: TextureKind) {
        guard kind.isAvailable else { return }
        selectedTexture = kind
    }

    /// Snooze (hide) the overlay for `minutes`, then auto-restore.
    func snooze(minutes: Int) {
        let until = Date().addingTimeInterval(TimeInterval(minutes * 60))
        snoozeUntil = until
        defaults.set(until, forKey: Keys.snoozeUntil)
        scheduleSnoozeTimer(until: until)
        applyState()
    }

    func cancelSnooze() {
        snoozeTimer?.invalidate(); snoozeTimer = nil
        snoozeUntil = nil
        defaults.removeObject(forKey: Keys.snoozeUntil)
        applyState()
    }

    // MARK: - Derived state

    var isSnoozing: Bool {
        guard let until = snoozeUntil else { return false }
        return until > Date()
    }

    var isBatteryPaused: Bool { pauseOnBattery && power.isOnBattery }

    /// True when the current frontmost app is on the exclusion list.
    var isExcludedAppFrontmost: Bool {
        guard let id = frontmost.frontmostBundleID else { return false }
        return excludedBundleIDs.contains(id)
    }

    /// The coordinate used for solar scheduling (CoreLocation, else manual).
    var effectiveCoordinate: CLLocationCoordinate2D? {
        if let c = location.coordinate { return c }
        if let lat = manualLatitude, let lon = manualLongitude {
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        return nil
    }

    var scheduleConfig: ScheduleConfig {
        ScheduleConfig(mode: scheduleMode,
                       customOnMinutes: customOnMinutes,
                       customOffMinutes: customOffMinutes,
                       solarDuringDay: solarDuringDay)
    }

    /// Whether the schedule currently allows the overlay.
    var scheduleAllowsNow: Bool {
        ScheduleEngine.allows(now: Date(), config: scheduleConfig, coordinate: effectiveCoordinate)
    }

    /// The single source of truth for whether the overlay should be visible.
    var isOverlayVisible: Bool {
        isEnabled
            && selectedTexture.isAvailable
            && !isSnoozing
            && !isBatteryPaused
            && !isExcludedAppFrontmost
            && scheduleAllowsNow
    }

    /// SF Symbol reflecting current state, for the menu-bar icon.
    var menuBarSymbol: String {
        if !isEnabled { return "circle" }
        if isSnoozing { return "moon.zzz" }
        if isBatteryPaused || isExcludedAppFrontmost || !scheduleAllowsNow { return "pause.circle" }
        return "circle.dotted.circle"
    }

    // MARK: - App exclusion

    func addExcludedApp(_ bundleID: String) {
        guard !bundleID.isEmpty, !excludedBundleIDs.contains(bundleID) else { return }
        excludedBundleIDs.append(bundleID)
    }

    func removeExcludedApp(_ bundleID: String) {
        excludedBundleIDs.removeAll { $0 == bundleID }
    }

    // MARK: - Per-display

    var displays: [DisplayInfo] { DisplayCatalog.current() }

    func isDisplayEnabled(_ id: String) -> Bool { !disabledDisplayKeys.contains(id) }

    func setDisplay(_ id: String, enabled: Bool) {
        if enabled { disabledDisplayKeys.remove(id) } else { disabledDisplayKeys.insert(id) }
    }

    // MARK: - Internals

    private func applyState() {
        overlay.apply(visible: isOverlayVisible,
                      kind: selectedTexture,
                      intensity: intensity,
                      disabledKeys: disabledDisplayKeys)
        objectWillChange.send()   // refresh derived UI (icon, status text)
    }

    @objc private func screensChanged() {
        applyState()
    }

    private func scheduleModeChanged() {
        scheduleTimer?.invalidate(); scheduleTimer = nil
        if scheduleMode != .off {
            // Re-evaluate the schedule once a minute (the only periodic timer in
            // the app — explicitly allowed; cost is negligible).
            let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.applyState() }
            }
            RunLoop.main.add(timer, forMode: .common)
            scheduleTimer = timer
        }
        if scheduleMode == .solar, location.coordinate == nil, !location.isDenied {
            location.requestIfNeeded()
        }
        applyState()
    }

    private func scheduleSnoozeTimer(until: Date) {
        snoozeTimer?.invalidate()
        let interval = max(until.timeIntervalSinceNow, 0)
        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.cancelSnooze() }
        }
        RunLoop.main.add(timer, forMode: .common)
        snoozeTimer = timer
    }

    private func registerHotKey() {
        hotKey = GlobalHotKey(keyCode: DefaultHotKey.keyCode,
                              modifiers: DefaultHotKey.modifiers) { [weak self] in
            self?.toggle()
        }
    }

    private enum Keys {
        static let isEnabled = "isEnabled"
        static let texture = "selectedTexture"
        static let intensity = "intensity"
        static let excluded = "excludedBundleIDs"
        static let pauseOnBattery = "pauseOnBattery"
        static let launchAtLogin = "launchAtLogin"
        static let scheduleMode = "scheduleMode"
        static let customOn = "customOnMinutes"
        static let customOff = "customOffMinutes"
        static let solarDay = "solarDuringDay"
        static let manualLat = "manualLatitude"
        static let manualLon = "manualLongitude"
        static let snoozeUntil = "snoozeUntil"
        static let disabledDisplays = "disabledDisplayKeys"
    }
}

// MARK: - Login item (SMAppService)

/// Registers/unregisters the app as a macOS login item. Uses `SMAppService`
/// (macOS 13+); no helper bundle or sandbox required for the main-app variant.
enum LoginItem {
    static func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
            } else {
                if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            }
        } catch {
            NSLog("MattePaper: login item update failed: \(error.localizedDescription)")
        }
    }

    /// Reconcile the stored preference with the actual system registration on
    /// launch (the user may have toggled it in System Settings).
    @MainActor static func syncFromSystem(into state: AppState) {
        let registered = (SMAppService.mainApp.status == .enabled)
        if registered != state.launchAtLogin {
            state.launchAtLogin = registered
        }
    }
}

// MARK: - Helpers

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

private extension UserDefaults {
    func setOptional(_ value: Double?, forKey key: String) {
        if let value { set(value, forKey: key) } else { removeObject(forKey: key) }
    }
    func optionalDouble(forKey key: String) -> Double? {
        object(forKey: key) != nil ? double(forKey: key) : nil
    }
}
