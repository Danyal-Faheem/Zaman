import AppKit
import Combine
import Foundation
import ServiceManagement

@MainActor
final class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    private let defaults: UserDefaults
    private let allowLoginServiceChanges: Bool
    private var suppressLoginMutation = false

    private enum Keys {
        static let country = "selectedCountryCode"
        static let city = "selectedCityName"
        static let locationMode = "locationMode"
        static let oldManual = "hasManuallySelectedLocation"
        static let latitude = "selectedLatitude"
        static let longitude = "selectedLongitude"
        static let timezone = "selectedTimezone"
        static let locationLabel = "selectedLocationLabel"
        static let adhan = "adhanNotificationsEnabled"
        static let iqama = "iqamaNotificationsEnabled"
        static let launch = "launchAtLogin"
        static let lastFetch = "lastFetchDate"
        static let showAdhan = "showAdhanCountdown"
        static let showIqama = "showIqamaCountdown"
        static let method = "calculationMethod"
        static let school = "calculationSchool"
        static let highLatitude = "highLatitudeRule"
        static let adjustments = "prayerAdjustments"
        static let iqamaOffsets = "iqamaOffsets"
    }

    @Published var selectedCountryCode: String {
        didSet { defaults.set(selectedCountryCode, forKey: Keys.country) }
    }

    @Published var selectedCityName: String {
        didSet { defaults.set(selectedCityName, forKey: Keys.city) }
    }

    @Published var locationMode: LocationMode {
        didSet { defaults.set(locationMode.rawValue, forKey: Keys.locationMode) }
    }

    @Published var selectedLocation: ResolvedLocation? {
        didSet {
            guard let location = selectedLocation else {
                defaults.removeObject(forKey: Keys.latitude)
                defaults.removeObject(forKey: Keys.longitude)
                defaults.removeObject(forKey: Keys.timezone)
                defaults.removeObject(forKey: Keys.locationLabel)
                return
            }
            defaults.set(location.latitude, forKey: Keys.latitude)
            defaults.set(location.longitude, forKey: Keys.longitude)
            defaults.set(location.timezone, forKey: Keys.timezone)
            defaults.set(location.label, forKey: Keys.locationLabel)
        }
    }

    @Published var adhanNotificationsEnabled: Bool {
        didSet { defaults.set(adhanNotificationsEnabled, forKey: Keys.adhan) }
    }

    @Published var iqamaNotificationsEnabled: Bool {
        didSet { defaults.set(iqamaNotificationsEnabled, forKey: Keys.iqama) }
    }

    @Published var launchAtLogin: Bool {
        didSet {
            defaults.set(launchAtLogin, forKey: Keys.launch)
            guard !suppressLoginMutation else { return }
            updateLaunchAtLogin(launchAtLogin)
        }
    }

    @Published private(set) var launchAtLoginStatus: SMAppService.Status = .notRegistered
    @Published var launchAtLoginError: String?

    @Published var showAdhanCountdown: Bool {
        didSet { defaults.set(showAdhanCountdown, forKey: Keys.showAdhan) }
    }

    @Published var showIqamaCountdown: Bool {
        didSet { defaults.set(showIqamaCountdown, forKey: Keys.showIqama) }
    }

    @Published var calculationSettings: PrayerCalculationSettings {
        didSet { saveCalculationSettings() }
    }

    @Published private(set) var legacyLocationMigrationNeeded: Bool

    init(userDefaults: UserDefaults = .standard, reconcileLoginStatus: Bool = true, allowLoginServiceChanges: Bool = true) {
        defaults = userDefaults
        self.allowLoginServiceChanges = allowLoginServiceChanges
        selectedCountryCode = userDefaults.string(forKey: Keys.country) ?? "AE"
        selectedCityName = userDefaults.string(forKey: Keys.city) ?? "Dubai"

        if let raw = userDefaults.string(forKey: Keys.locationMode), let mode = LocationMode(rawValue: raw) {
            locationMode = mode
            legacyLocationMigrationNeeded = false
        } else {
            locationMode = .fixed
            legacyLocationMigrationNeeded = userDefaults.object(forKey: Keys.oldManual) != nil
        }

        if let latitude = userDefaults.object(forKey: Keys.latitude) as? Double,
           let longitude = userDefaults.object(forKey: Keys.longitude) as? Double,
           let timezone = userDefaults.string(forKey: Keys.timezone) {
            selectedLocation = ResolvedLocation(
                latitude: latitude,
                longitude: longitude,
                label: userDefaults.string(forKey: Keys.locationLabel) ?? userDefaults.string(forKey: Keys.city) ?? "Dubai",
                timezone: timezone
            )
        } else {
            selectedLocation = nil
        }

        adhanNotificationsEnabled = userDefaults.object(forKey: Keys.adhan) as? Bool ?? false
        iqamaNotificationsEnabled = userDefaults.object(forKey: Keys.iqama) as? Bool ?? false
        launchAtLogin = userDefaults.object(forKey: Keys.launch) as? Bool ?? false
        showAdhanCountdown = userDefaults.object(forKey: Keys.showAdhan) as? Bool ?? true
        showIqamaCountdown = userDefaults.object(forKey: Keys.showIqama) as? Bool ?? true
        calculationSettings = Self.loadCalculationSettings(from: userDefaults)

        if reconcileLoginStatus {
            reconcileLaunchAtLogin()
        }
    }

    var hasManuallySelectedLocation: Bool { locationMode == .fixed }

    var lastFetchDate: Date? {
        get { defaults.object(forKey: Keys.lastFetch) as? Date }
        set { defaults.set(newValue, forKey: Keys.lastFetch) }
    }

    var needsLocationUpdate: Bool {
        guard let lastFetchDate else { return true }
        return !Calendar.current.isDateInToday(lastFetchDate)
    }

    func selectLocation(countryCode: String, cityName: String, isManual: Bool = true) {
        selectedCountryCode = countryCode
        selectedCityName = cityName
        if isManual { locationMode = .fixed }
    }

    func setAutomaticLocation() {
        locationMode = .automatic
    }

    func setFixedLocation(_ location: ResolvedLocation? = nil) {
        if let location { selectedLocation = location }
        locationMode = .fixed
    }

    func resolveLegacyLocationMigration(useAutomatic: Bool) {
        locationMode = useAutomatic ? .automatic : .fixed
        legacyLocationMigrationNeeded = false
        defaults.removeObject(forKey: Keys.oldManual)
    }

    func reconcileLaunchAtLogin() {
        let status = SMAppService.mainApp.status
        launchAtLoginStatus = status
        suppressLoginMutation = true
        launchAtLogin = status == .enabled
        suppressLoginMutation = false
        if status != .requiresApproval {
            launchAtLoginError = nil
        } else {
            launchAtLoginError = "Launch at login requires approval in System Settings."
        }
    }

    func openLaunchAtLoginSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        guard allowLoginServiceChanges else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            let message = error.localizedDescription
            reconcileLaunchAtLogin()
            launchAtLoginError = message
            return
        }
        reconcileLaunchAtLogin()
    }

    private func saveCalculationSettings() {
        defaults.set(calculationSettings.method.rawValue, forKey: Keys.method)
        defaults.set(calculationSettings.school, forKey: Keys.school)
        defaults.set(calculationSettings.highLatitudeRule.rawValue, forKey: Keys.highLatitude)
        defaults.set(dictionary(for: calculationSettings.adjustments), forKey: Keys.adjustments)
        defaults.set(dictionary(for: calculationSettings.iqamaOffsets), forKey: Keys.iqamaOffsets)
    }

    private func dictionary(for values: [PrayerType: Int]) -> [String: Int] {
        Dictionary(uniqueKeysWithValues: values.map { ($0.key.rawValue, $0.value) })
    }

    private static func loadCalculationSettings(from defaults: UserDefaults) -> PrayerCalculationSettings {
        var settings = PrayerCalculationSettings()
        if let rawMethod = defaults.object(forKey: Keys.method) as? Int,
           let method = PrayerCalculationMethod(rawValue: rawMethod) {
            settings.method = method
        }
        if let school = defaults.object(forKey: Keys.school) as? Int {
            settings.school = school
        }
        if let rawRule = defaults.string(forKey: Keys.highLatitude) {
            settings.highLatitudeRule = HighLatitudeRule(rawValue: rawRule)
                ?? legacyRule(rawRule)
                ?? settings.highLatitudeRule
        }
        if let values = defaults.dictionary(forKey: Keys.adjustments) as? [String: Int] {
            settings.adjustments = prayerValues(values)
        }
        if let values = defaults.dictionary(forKey: Keys.iqamaOffsets) as? [String: Int] {
            settings.iqamaOffsets = prayerValues(values)
        }
        return settings
    }

    private static func prayerValues(_ values: [String: Int]) -> [PrayerType: Int] {
        Dictionary(uniqueKeysWithValues: values.compactMap { key, value in
            PrayerType(rawValue: key).map { ($0, value) }
        })
    }

    private static func legacyRule(_ rawValue: String) -> HighLatitudeRule? {
        switch rawValue {
        case "middleOfTheNight": .middleOfTheNight
        case "oneSeventh": .oneSeventh
        case "angleBased": .angleBased
        default: nil
        }
    }
}
