import SwiftUI
import MapKit
import ServiceManagement
import AppKit
import CoreLocation

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    private let onSelectLocation: ((ResolvedLocation) -> Void)?
    private let onRetryLocation: (() -> Void)?
    @ObservedObject private var locationManager: LocationManager
    @ObservedObject private var settings: SettingsManager
    @ObservedObject private var notificationManager: NotificationManager
    @State private var locationQuery = ""
    @State private var locationResults: [MKMapItem] = []
    @State private var isSearching = false
    @State private var showNotificationAlert = false
    @State private var showLegacyPrompt = false
    @State private var locationSearchError: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var searchGeneration = 0
    @State private var hasSearched = false

    init(onSelectLocation: ((ResolvedLocation) -> Void)? = nil,
         onRetryLocation: (() -> Void)? = nil,
         settings: SettingsManager = .shared,
         notificationManager: NotificationManager = .shared,
         locationManager: LocationManager = .shared) {
        self.onSelectLocation = onSelectLocation
        self.onRetryLocation = onRetryLocation
        _locationManager = ObservedObject(wrappedValue: locationManager)
        _settings = ObservedObject(wrappedValue: settings)
        _notificationManager = ObservedObject(wrappedValue: notificationManager)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Settings").font(.title2.weight(.semibold))
                Spacer()
                Button("Close", systemImage: "xmark.circle.fill") { dismiss() }
                    .labelStyle(.iconOnly).buttonStyle(.plain)
                    .accessibilityLabel("Close settings")
            }.padding()
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    locationSection
                    calculationSection
                    notificationSection
                    displaySection
                    loginSection
                    aboutSection
                }.padding()
            }
        }
        .frame(width: 390, height: 650)
        .background(.regularMaterial)
        .onDisappear {
            searchGeneration += 1
            searchTask?.cancel()
        }
        .onAppear {
            showLegacyPrompt = settings.legacyLocationMigrationNeeded
            if !AppDelegate.isUITesting && !AppDelegate.isUnitTesting {
                settings.reconcileLaunchAtLogin()
                notificationManager.refreshAuthorization()
            }
        }
        .alert("Keep using your saved city?", isPresented: $showLegacyPrompt) {
            Button("Use Automatic Location") { settings.resolveLegacyLocationMigration(useAutomatic: true) }
            Button("Keep Saved City", role: .cancel) { settings.resolveLegacyLocationMigration(useAutomatic: false) }
        } message: {
            Text("Choose once. Zaman will keep the saved city until you explicitly change this choice.")
        }
        .alert("Notification Permission Required", isPresented: $showNotificationAlert) {
            Button("Open System Settings") { openNotificationsSettings() }
            Button("Cancel", role: .cancel) { disableNotifications() }
        } message: {
            Text("Allow notifications for Zaman in System Settings to receive prayer alerts.")
        }
    }

    private var locationSection: some View {
        SettingsSection(title: "Location", icon: "location.fill") {
            VStack(alignment: .leading, spacing: 10) {
                Picker("Location mode", selection: $settings.locationMode) {
                    ForEach(LocationMode.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).accessibilityLabel("Location mode")
                    .onChange(of: settings.locationMode) { _, mode in
                        searchGeneration += 1
                        searchTask?.cancel()
                        locationResults = []
                        locationSearchError = nil
                        isSearching = false
                        hasSearched = false
                        if mode == .automatic {
                            onRetryLocation?()
                            if onRetryLocation == nil { locationManager.requestLocation() }
                        }
                    }
                if settings.locationMode == .automatic {
                    Text("Uses your Mac’s location when permission is available.")
                        .font(.caption).foregroundStyle(.secondary)
                    if locationManager.authorizationStatus == .denied || locationManager.authorizationStatus == .restricted {
                        Text("Location permission is unavailable.").font(.caption).foregroundStyle(.orange)
                        Button("Open Location Settings") { openLocationSettings() }
                    }
                    if let error = locationManager.error {
                        Text(error).font(.caption).foregroundStyle(.orange)
                    }
                    Button("Retry Location", systemImage: "location.fill") {
                        onRetryLocation?()
                        if onRetryLocation == nil { locationManager.requestLocation() }
                    }.accessibilityLabel("Retry automatic location")
                } else {
                    HStack(spacing: 8) {
                        TextField("Search any city", text: $locationQuery)
                            .textFieldStyle(.roundedBorder).accessibilityLabel("Search city")
                            .onChange(of: locationQuery) { _, _ in
                                hasSearched = false
                                locationResults = []
                                locationSearchError = nil
                                isSearching = false
                            }
                            .onSubmit { searchLocations() }
                        Button("Search", systemImage: "magnifyingglass") { searchLocations() }
                            .labelStyle(.iconOnly).accessibilityLabel("Search city")
                    }
                    Text("Press Return or Search to find a city.")
                        .font(.caption).foregroundStyle(.secondary)
                    if let locationSearchError { Text(locationSearchError).font(.caption).foregroundStyle(.orange) }
                    if isSearching { ProgressView().controlSize(.small) }
                    ForEach(Array(locationResults.prefix(5).enumerated()), id: \.offset) { _, item in
                        Button { choose(item) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name ?? "Unknown place")
                                Text(item.placemark.title ?? "").font(.caption).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(.plain).accessibilityLabel("Choose \(item.name ?? "city")")
                    }
                    if hasSearched && !isSearching && locationResults.isEmpty && locationSearchError == nil {
                        Text("No matching cities. Try another name.").font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Saved city: \(settings.selectedLocation?.label ?? "\(settings.selectedCityName), \(settings.selectedCountryCode)")")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var calculationSection: some View {
        SettingsSection(title: "Prayer calculation", icon: "clock.arrow.2.circlepath") {
            VStack(alignment: .leading, spacing: 10) {
                settingPicker("Method", selection: calculationBinding(\.method)) {
                    ForEach(PrayerCalculationMethod.allCases) { Text($0.title).tag($0) }
                }
                settingPicker("Asr", selection: calculationBinding(\.school)) {
                    Text("Standard").tag(0); Text("Hanafi").tag(1)
                }
                settingPicker("High latitude", selection: calculationBinding(\.highLatitudeRule)) {
                    ForEach(HighLatitudeRule.allCases) { Text($0.title).tag($0) }
                }
                Text("Adjustments (minutes)").font(.subheadline.weight(.medium))
                ForEach(PrayerType.allCases) { prayer in
                    HStack {
                        Text(prayer.rawValue); Spacer()
                        Stepper(value: adjustmentBinding(for: prayer), in: -60...60) {
                            Text(minutes(adjustmentBinding(for: prayer).wrappedValue)).monospacedDigit().frame(minWidth: 52, alignment: .trailing)
                        }.accessibilityLabel("\(prayer.rawValue) adjustment")
                    }
                }
                Text("Iqama offsets are personal estimates (minutes)").font(.caption).foregroundStyle(.secondary)
                ForEach(PrayerType.allCases.filter(\.hasIqama)) { prayer in
                    HStack {
                        Text(prayer.rawValue); Spacer()
                        Stepper(value: iqamaBinding(for: prayer), in: 0...180) {
                            Text("+\(iqamaBinding(for: prayer).wrappedValue)m").monospacedDigit().frame(minWidth: 52, alignment: .trailing)
                        }.accessibilityLabel("\(prayer.rawValue) Iqama offset")
                    }
                }
            }
        }
    }

    private var notificationSection: some View {
        SettingsSection(title: "Notifications", icon: "bell.fill") {
            VStack(spacing: 10) {
                SettingsToggle(title: "Adhan Notifications", subtitle: "Alert at prayer time", isOn: $settings.adhanNotificationsEnabled, icon: "speaker.wave.2.fill")
                    .onChange(of: settings.adhanNotificationsEnabled) { _, enabled in if enabled { requestNotificationPermission() } }
                Divider()
                SettingsToggle(title: "Iqama Notifications", subtitle: "Alert at Iqama time", isOn: $settings.iqamaNotificationsEnabled, icon: "bell.badge.fill")
                    .onChange(of: settings.iqamaNotificationsEnabled) { _, enabled in if enabled { requestNotificationPermission() } }
            }
        }
    }

    private var displaySection: some View {
        SettingsSection(title: "Display", icon: "eye.fill") {
            VStack(spacing: 10) {
                SettingsToggle(title: "Show Adhan Countdown", subtitle: "Show countdown in the menu bar", isOn: $settings.showAdhanCountdown, icon: "clock.fill")
                Divider()
                SettingsToggle(title: "Show Iqama Countdown", subtitle: "Show countdown in the menu bar", isOn: $settings.showIqamaCountdown, icon: "timer")
            }
        }
    }

    private var loginSection: some View {
        SettingsSection(title: "General", icon: "gear") {
            VStack(alignment: .leading, spacing: 6) {
                SettingsToggle(title: "Launch at Login", subtitle: "Start Zaman when you log in", isOn: $settings.launchAtLogin, icon: "power")
                Text(loginStatusTitle).font(.caption).foregroundStyle(.secondary)
                if let error = settings.launchAtLoginError {
                    Text(error).font(.caption).foregroundStyle(.orange)
                    Button("Open Login Items") { settings.openLaunchAtLoginSettings() }
                } else if settings.launchAtLoginStatus == .requiresApproval {
                    Button("Approve in System Settings") { settings.openLaunchAtLoginSettings() }
                }
            }
        }
    }

    private var aboutSection: some View {
        SettingsSection(title: "About", icon: "info.circle.fill") {
            VStack(spacing: 8) {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                Divider()
                LabeledContent("Data source", value: "Aladhan")
                LabeledContent("Calculation", value: settings.calculationSettings.method.title)
                LabeledContent("Time format", value: DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "—")
            }.font(.subheadline)
        }
    }

    private func settingPicker<S: Hashable, Content: View>(_ title: String, selection: Binding<S>, @ViewBuilder content: () -> Content) -> some View {
        HStack { Text(title); Spacer(); Picker(title, selection: selection, content: content).labelsHidden().fixedSize() }
    }

    private func calculationBinding<Value>(_ keyPath: WritableKeyPath<PrayerCalculationSettings, Value>) -> Binding<Value> {
        Binding(get: { settings.calculationSettings[keyPath: keyPath] }, set: { settings.calculationSettings[keyPath: keyPath] = $0 })
    }
    private func adjustmentBinding(for prayer: PrayerType) -> Binding<Int> {
        Binding(get: { settings.calculationSettings.adjustments[prayer, default: 0] }, set: { settings.calculationSettings.adjustments[prayer] = $0 })
    }
    private func iqamaBinding(for prayer: PrayerType) -> Binding<Int> {
        Binding(get: { settings.calculationSettings.iqamaOffsets[prayer, default: 0] }, set: { settings.calculationSettings.iqamaOffsets[prayer] = $0 })
    }
    private func minutes(_ value: Int) -> String { value == 0 ? "0m" : value > 0 ? "+\(value)m" : "−\(abs(value))m" }

    private func searchLocations() {
        searchTask?.cancel()
        searchGeneration += 1
        let generation = searchGeneration
        locationSearchError = nil
        guard !locationQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { locationResults = []; isSearching = false; hasSearched = false; return }
        hasSearched = true
        isSearching = true
        let query = locationQuery
        searchTask = Task {
            let request = MKLocalSearch.Request(); request.naturalLanguageQuery = query; request.resultTypes = .address
            do {
                let response = try await MKLocalSearch(request: request).start()
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard generation == searchGeneration, settings.locationMode == .fixed, locationQuery == query else { return }
                    locationResults = response.mapItems
                    isSearching = false
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard generation == searchGeneration, settings.locationMode == .fixed, locationQuery == query else { return }
                    locationSearchError = error.localizedDescription
                    isSearching = false
                }
            }
        }
    }
    private func choose(_ item: MKMapItem) {
        let place = item.name ?? item.placemark.locality ?? "Selected location"
        let coordinate = item.placemark.coordinate
        guard CLLocationCoordinate2DIsValid(coordinate) else { locationSearchError = "This place has no usable coordinates."; return }
        searchGeneration += 1
        let generation = searchGeneration
        searchTask?.cancel()
        if let timezone = item.placemark.timeZone?.identifier {
            selectLocation(ResolvedLocation(latitude: coordinate.latitude, longitude: coordinate.longitude, label: place, timezone: timezone))
            return
        }
        let query = locationQuery
        searchTask = Task {
            do {
                guard let placemark = try await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)).first,
                      let timezone = placemark.timeZone?.identifier else { throw CLError(.geocodeFoundNoResult) }
                await MainActor.run {
                    guard generation == searchGeneration, settings.locationMode == .fixed, locationQuery == query else { return }
                    selectLocation(ResolvedLocation(latitude: coordinate.latitude, longitude: coordinate.longitude, label: place, timezone: timezone))
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard generation == searchGeneration, settings.locationMode == .fixed, locationQuery == query else { return }
                    locationSearchError = "Could not determine this city’s timezone. Try another result."
                }
            }
        }
    }
    private func selectLocation(_ location: ResolvedLocation) {
        if let onSelectLocation { onSelectLocation(location) } else { settings.setFixedLocation(location) }
        locationQuery = location.label; locationResults = []; locationSearchError = nil
    }
    private func requestNotificationPermission() {
        Task { if !(await notificationManager.requestAuthorization()) { await MainActor.run { showNotificationAlert = true } } }
    }
    private func disableNotifications() { settings.adhanNotificationsEnabled = false; settings.iqamaNotificationsEnabled = false }
    private func openNotificationsSettings() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!) }
    private func openLocationSettings() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!) }
    private var loginStatusTitle: String {
        switch settings.launchAtLoginStatus {
        case .enabled: return "Enabled"
        case .requiresApproval: return "Pending approval"
        case .notRegistered: return "Disabled"
        case .notFound: return "Unavailable"
        @unknown default: return "Status unavailable"
        }
    }
}

struct SettingsSection<Content: View>: View {
    let title: String; let icon: String; @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.headline)
            VStack { content }.padding().background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

struct SettingsToggle: View {
    let title: String; let subtitle: String; @Binding var isOn: Bool; let icon: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) { Text(title).font(.subheadline.weight(.medium)); Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            Spacer(); Toggle(title, isOn: $isOn).labelsHidden().accessibilityIdentifier(title).accessibilityLabel(title)
        }
    }
}

#Preview { SettingsView() }
