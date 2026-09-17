import AppKit
import Combine
import CoreLocation
import Foundation

@MainActor
final class PrayerTimesViewModel: ObservableObject {
    @Published var prayerTimes: [PrayerTime] = []
    @Published var prayerDays: [PrayerDay] = []
    @Published var countries: [Country] = []
    @Published var selectedCountry: Country?
    @Published var selectedCity: City?
    @Published var selectedCountryCode = "AE"
    @Published var selectedCityName = "Dubai"
    @Published var selectedLocation: ResolvedLocation?
    @Published var locationMode: LocationMode = .fixed
    @Published var isLoading = false
    @Published var error: String?
    @Published var errorLastUpdated: Date?
    @Published var upcomingEvent: UpcomingEvent?
    @Published var nextPrayer: PrayerTime?
    @Published var menuBarTitle = ""
    @Published var showCountdown = false
    @Published var currentHijriDate = ""
    @Published var currentMethodName: String?
    @Published var isStale = false
    @Published var lastUpdated: Date?

    var currentCities: [City] { selectedCountry?.cities ?? [] }
    var hijriDate: String { currentHijriDate }

    var gregorianDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeZone = selectedLocation.flatMap { TimeZone(identifier: $0.timezone) } ?? .current
        return formatter.string(from: now())
    }

    var currentLocationText: String {
        guard let selectedLocation else {
            if let city = selectedCity, let country = selectedCountry { return "\(city.name), \(country.name)" }
            return "Select location"
        }
        let timezone = TimeZone(identifier: selectedLocation.timezone)
        let difference = timezone.map(timezoneDifference) ?? ""
        return difference.isEmpty ? selectedLocation.label : "\(selectedLocation.label) (\(difference))"
    }

    let apiService: PrayerAPIService
    let settings: SettingsManager
    let locationManager: LocationManager
    let notificationManager: NotificationManager
    private let cacheDefaults: UserDefaults
    private let now: () -> Date
    private var cancellables = Set<AnyCancellable>()
    private var observerTokens = [NSObjectProtocol]()
    private var timer: Timer?
    private var midnightTimer: Timer?
    private var refreshTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var refreshGeneration = 0
    private var retryIndex = 0
    private var isChangingLocation = false

    private let countdownThreshold: TimeInterval = 15 * 60

    init(
        apiService: PrayerAPIService = .shared,
        settings: SettingsManager = .shared,
        locationManager: LocationManager = .shared,
        notificationManager: NotificationManager = .shared,
        cacheDefaults: UserDefaults = .standard,
        now: @escaping () -> Date = Date.init,
        autoStart: Bool = true
    ) {
        self.apiService = apiService
        self.settings = settings
        self.locationManager = locationManager
        self.notificationManager = notificationManager
        self.cacheDefaults = cacheDefaults
        self.now = now
        selectedCountryCode = settings.selectedCountryCode
        selectedCityName = settings.selectedCityName
        selectedLocation = settings.selectedLocation
        locationMode = settings.locationMode
        if autoStart {
            observeChanges()
            startTimer()
            scheduleMidnightTimer()
            observeSystemEvents()
        }
    }

    deinit {
        timer?.invalidate()
        midnightTimer?.invalidate()
        refreshTask?.cancel()
        retryTask?.cancel()
        cancellables.removeAll()
        observerTokens.forEach {
            NotificationCenter.default.removeObserver($0)
            NSWorkspace.shared.notificationCenter.removeObserver($0)
        }
        observerTokens.removeAll()
    }

    func loadData() async {
        isLoading = true
        error = nil
        do {
            countries = try await apiService.fetchCountriesAndCities()
            restoreSelection()
            if locationMode == .automatic {
                if let cachedLocation = settings.selectedLocation {
                    _ = loadCache(for: cachedLocation)
                }
                locationManager.setAutomaticUpdates(true)
            } else if selectedLocation == nil, let city = selectedCity {
                await resolveCity(city, generation: refreshGeneration)
            } else {
                await fetchPrayerTimes()
            }
        } catch {
            show(error)
        }
        isLoading = false
    }

    func fetchPrayerTimes() async {
        retryTask?.cancel()
        retryIndex = 0
        refreshGeneration += 1
        let generation = refreshGeneration
        refreshTask?.cancel()
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performRefresh(manual: true, generation: generation)
        }
        refreshTask = task
        await task.value
    }

    func refresh() async {
        await fetchPrayerTimes()
    }

    func selectCountry(_ country: Country) {
        guard !isChangingLocation else { return }
        invalidateCurrentSchedule()
        isChangingLocation = true
        selectedCountry = country
        selectedCountryCode = country.id
        if let city = country.cities.first {
            selectCityImmediately(city)
            if location(for: city) == nil {
                Task { await resolveCity(city, generation: refreshGeneration) }
                isChangingLocation = false
                return
            }
        } else {
            selectedCity = nil
            selectedCityName = ""
            selectedLocation = nil
            settings.selectedLocation = nil
        }
        isChangingLocation = false
        Task { await fetchPrayerTimes() }
    }

    func selectCity(_ city: City) {
        guard !isChangingLocation else { return }
        invalidateCurrentSchedule()
        selectedCountryCode = city.countryCode
        selectedCityName = city.name
        selectedCity = city
        locationMode = .fixed
        settings.locationMode = .fixed
        if let location = location(for: city) {
            applyFixedCity(city, location: location)
            Task { await fetchPrayerTimes() }
        } else {
            Task { await resolveCity(city, generation: refreshGeneration) }
        }
    }

    func onCountryChanged(_ countryCode: String) {
        guard let country = countries.first(where: { $0.id == countryCode }) else { return }
        selectCountry(country)
    }

    func onCityChanged(_ cityName: String) {
        guard let city = currentCities.first(where: { $0.name == cityName }) else { return }
        selectCity(city)
    }

    func selectResolvedLocation(_ location: ResolvedLocation) {
        invalidateCurrentSchedule()
        selectedLocation = location
        locationMode = .fixed
        settings.setFixedLocation(location)
        Task { await fetchPrayerTimes() }
    }

    func setAutomaticLocation() {
        invalidateCurrentSchedule()
        locationMode = .automatic
        settings.setAutomaticLocation()
        locationManager.setAutomaticUpdates(true)
    }

    func setFixedLocation(_ location: ResolvedLocation? = nil) {
        invalidateCurrentSchedule()
        locationManager.setAutomaticUpdates(false)
        if let location { selectedLocation = location; settings.setFixedLocation(location) }
        locationMode = .fixed
        if location == nil { settings.locationMode = .fixed }
        Task { await fetchPrayerTimes() }
    }

    var locationAuthorizationStatus: CLAuthorizationStatus { locationManager.authorizationStatus }
    var locationError: String? { locationManager.error }

    func retryLocation() {
        locationManager.requestLocation()
    }

    func updateUpcomingEvent() {
        let current = now()
        let allTimes = prayerDays.flatMap(\.prayerTimes)
        nextPrayer = allTimes
            .filter { $0.type != .sunrise && $0.adhanTime >= current }
            .min { $0.adhanTime < $1.adhanTime }

        var events: [UpcomingEvent] = []
        for prayer in allTimes where prayer.type != .sunrise {
            let displayEnd = prayer.adhanTime.addingTimeInterval(60)
            if settings.showAdhanCountdown && (prayer.adhanTime > current || current < displayEnd) {
                events.append(UpcomingEvent(type: .adhan(prayer.type), time: prayer.adhanTime))
            }
            if settings.showIqamaCountdown, let iqama = prayer.iqamaTime, iqama > current, current >= displayEnd {
                events.append(UpcomingEvent(type: .iqama(prayer.type), time: iqama))
            }
        }
        upcomingEvent = events.filter { $0.time > current || current.timeIntervalSince($0.time) < 60 }.min { $0.time < $1.time }
        guard let upcomingEvent else {
            showCountdown = false
            return
        }
        let remaining = upcomingEvent.timeRemaining(from: current)
        if case .adhan = upcomingEvent.type,
           current >= upcomingEvent.time,
           current < upcomingEvent.time.addingTimeInterval(60) {
            showCountdown = settings.showAdhanCountdown
        } else {
            showCountdown = remaining > 0 && remaining <= countdownThreshold
        }
    }

    func updateMenuBarTitle() {
        guard let upcomingEvent else {
            menuBarTitle = ""
            return
        }
        let current = now()
        if case .adhan(let prayer) = upcomingEvent.type,
           current >= upcomingEvent.time,
           current < upcomingEvent.time.addingTimeInterval(60) {
            menuBarTitle = settings.showAdhanCountdown ? "\(prayer.rawValue) Adhan" : ""
            return
        }
        let remaining = upcomingEvent.timeRemaining(from: current)
        guard remaining > 0 && remaining <= countdownThreshold else {
            menuBarTitle = ""
            return
        }
        let enabled = upcomingEvent.isIqama ? settings.showIqamaCountdown : settings.showAdhanCountdown
        menuBarTitle = enabled ? "\(upcomingEvent.formattedTimeRemaining(from: current)): \(upcomingEvent.displayName)" : ""
    }

    private func performRefresh(manual: Bool, generation suppliedGeneration: Int? = nil) async {
        guard !isLoading || manual else { return }
        clearExpiredSchedule()
        guard let location = effectiveLocation() else {
            if locationMode == .automatic { locationManager.setAutomaticUpdates(true) }
            error = "Choose a fixed location or allow location access."
            isLoading = false
            return
        }
        let generation: Int
        if let suppliedGeneration {
            generation = suppliedGeneration
        } else {
            refreshGeneration += 1
            generation = refreshGeneration
        }
        isLoading = true
        do {
            let requestSettings = settings.calculationSettings
            let results = try await apiService.fetchPrayerDays(location: location, settings: requestSettings, from: now(), count: 3)
            guard generation == refreshGeneration,
                  location == effectiveLocation(),
                  requestSettings == settings.calculationSettings else {
                if generation == refreshGeneration { isLoading = false }
                return
            }
            let days = results.map(\.day)
            apply(results: results, days: days, location: location, stale: false)
            retryIndex = 0
            retryTask?.cancel()
        } catch is CancellationError {
            if generation == refreshGeneration { isLoading = false }
            return
        } catch {
            guard generation == refreshGeneration else { return }
            _ = loadCache(for: location)
            show(error)
            scheduleRetry()
        }
        isLoading = false
    }

    private func apply(results: [PrayerFetchResult], days: [PrayerDay], location: ResolvedLocation, stale: Bool) {
        prayerDays = days
        let calendar = calendar(for: location.timezone)
        let today = calendar.startOfDay(for: now())
        let todayResult = results.first(where: { calendar.isDate($0.day.date, inSameDayAs: today) })
        prayerTimes = todayResult?.day.prayerTimes ?? []
        currentHijriDate = todayResult?.hijriDate ?? ""
        currentMethodName = todayResult?.methodName
        selectedLocation = location
        settings.selectedLocation = location
        isStale = stale
        lastUpdated = results.map(\.fetchedAt).max()
        if !stale {
            error = nil
            errorLastUpdated = nil
            settings.lastFetchDate = lastUpdated
            cache(results: results, location: location)
        }
        updateUpcomingEvent()
        updateMenuBarTitle()
        notificationManager.scheduleNotifications(for: days, settings: settings, locationID: location.id, now: now())
        scheduleMidnightTimer()
    }

    private func effectiveLocation() -> ResolvedLocation? {
        if locationMode == .automatic { return locationManager.resolvedLocation ?? settings.selectedLocation }
        return settings.selectedLocation
    }

    private func restoreSelection() {
        guard let country = countries.first(where: { $0.id == settings.selectedCountryCode }) else { return }
        selectedCountry = country
        selectedCountryCode = country.id
        selectedCity = country.cities.first(where: { $0.name == settings.selectedCityName }) ?? country.cities.first
        selectedCityName = selectedCity?.name ?? settings.selectedCityName
        selectedLocation = settings.selectedLocation
    }

    private func selectCityImmediately(_ city: City) {
        selectedCountryCode = city.countryCode
        selectedCityName = city.name
        selectedCity = city
        locationMode = .fixed
        settings.selectLocation(countryCode: city.countryCode, cityName: city.name)
        if let location = location(for: city) {
            applyFixedCity(city, location: location)
        } else {
            selectedLocation = nil
            settings.selectedLocation = nil
        }
    }

    private func location(for city: City) -> ResolvedLocation? {
        guard let latitude = city.latitude, let longitude = city.longitude else { return nil }
        return ResolvedLocation(latitude: latitude, longitude: longitude, label: city.name, timezone: city.timezone)
    }

    private func applyFixedCity(_ city: City, location: ResolvedLocation) {
        selectedCity = city
        selectedLocation = location
        locationMode = .fixed
        settings.setFixedLocation(location)
        locationManager.setAutomaticUpdates(false)
    }

    private func resolveCity(_ city: City, generation: Int) async {
        do {
            let location = try await locationManager.resolve(city: city)
            guard generation == refreshGeneration, locationMode == .fixed, selectedCity?.id == city.id else { return }
            applyFixedCity(city, location: location)
            await fetchPrayerTimes()
        } catch {
            guard generation == refreshGeneration, locationMode == .fixed, selectedCity?.id == city.id else { return }
            show(error)
        }
    }

    private func invalidateCurrentSchedule() {
        refreshGeneration += 1
        refreshTask?.cancel()
        retryTask?.cancel()
        retryIndex = 0
        isLoading = false
        prayerDays = []
        prayerTimes = []
        currentHijriDate = ""
        currentMethodName = nil
        lastUpdated = nil
        isStale = false
        upcomingEvent = nil
        nextPrayer = nil
        menuBarTitle = ""
        notificationManager.removeAllNotifications()
    }

    private func clearExpiredSchedule() {
        guard let location = selectedLocation, !prayerDays.isEmpty else { return }
        let calendar = calendar(for: location.timezone)
        guard let today = prayerDays.first(where: { calendar.isDate($0.date, inSameDayAs: now()) }) else {
            prayerDays = []
            prayerTimes = []
            currentHijriDate = ""
            currentMethodName = nil
            lastUpdated = nil
            isStale = false
            upcomingEvent = nil
            nextPrayer = nil
            menuBarTitle = ""
            showCountdown = false
            notificationManager.removeAllNotifications()
            return
        }
        guard today.prayerTimes != prayerTimes else { return }
        prayerTimes = today.prayerTimes
        currentHijriDate = ""
        currentMethodName = nil
        lastUpdated = nil
        isStale = true
        updateUpcomingEvent()
        updateMenuBarTitle()
        return
    }

    private func observeChanges() {
        settings.$locationMode.dropFirst().sink { [weak self] mode in
            guard let self else { return }
            locationMode = mode
            locationManager.setAutomaticUpdates(mode == .automatic)
            invalidateCurrentSchedule()
            Task { await self.fetchPrayerTimes() }
        }.store(in: &cancellables)
        settings.$selectedLocation.dropFirst().sink { [weak self] location in
            self?.selectedLocation = location
        }.store(in: &cancellables)
        settings.$calculationSettings.dropFirst().sink { [weak self] _ in
            guard let self else { return }
            invalidateCurrentSchedule()
            Task { await self.fetchPrayerTimes() }
        }.store(in: &cancellables)
        settings.$adhanNotificationsEnabled.dropFirst().sink { [weak self] _ in
            Task { @MainActor in self?.rescheduleNotifications() }
        }.store(in: &cancellables)
        settings.$iqamaNotificationsEnabled.dropFirst().sink { [weak self] _ in
            Task { @MainActor in self?.rescheduleNotifications() }
        }.store(in: &cancellables)
        settings.$showAdhanCountdown.dropFirst().sink { [weak self] _ in self?.updateDisplay() }.store(in: &cancellables)
        settings.$showIqamaCountdown.dropFirst().sink { [weak self] _ in self?.updateDisplay() }.store(in: &cancellables)
        locationManager.$resolvedLocation.compactMap { $0 }.sink { [weak self] location in
            guard let self, self.locationMode == .automatic else { return }
            self.invalidateCurrentSchedule()
            self.selectedLocation = location
            self.settings.selectedLocation = location
            Task { await self.fetchPrayerTimes() }
        }.store(in: &cancellables)
        notificationManager.$isAuthorized.dropFirst().sink { [weak self] _ in
            Task { @MainActor in self?.rescheduleNotifications() }
        }.store(in: &cancellables)
    }

    private func updateDisplay() {
        updateUpcomingEvent()
        updateMenuBarTitle()
    }

    private func rescheduleNotifications() {
        guard let location = selectedLocation else { return }
        notificationManager.scheduleNotifications(for: prayerDays, settings: settings, locationID: location.id, now: now())
    }

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateUpcomingEvent()
                self?.updateMenuBarTitle()
            }
        }
    }

    private func scheduleMidnightTimer() {
        midnightTimer?.invalidate()
        guard let location = effectiveLocation() else { return }
        let calendar = calendar(for: location.timezone)
        guard let midnight = calendar.nextDate(after: now(), matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime) else { return }
        midnightTimer = Timer.scheduledTimer(withTimeInterval: midnight.timeIntervalSince(now()), repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.invalidateCurrentSchedule()
                await self?.fetchPrayerTimes()
                self?.scheduleMidnightTimer()
            }
        }
    }

    private func observeSystemEvents() {
        observerTokens.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.locationMode == .automatic { self.locationManager.requestLocation() }
                await self.performRefresh(manual: false)
            }
        })
        observerTokens.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.performRefresh(manual: false) }
        })
        observerTokens.append(NotificationCenter.default.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.invalidateCurrentSchedule()
                await self.fetchPrayerTimes()
            }
        })
    }

    private func scheduleRetry() {
        guard retryIndex < 3 else { return }
        let delays: [UInt64] = [30, 120, 600]
        let delay = delays[retryIndex]
        retryIndex += 1
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            await self?.performRefresh(manual: false)
        }
    }

    private func show(_ error: Error) {
        self.error = error.localizedDescription
        errorLastUpdated = now()
    }

    private func updateDisplayCache(_ entry: CacheEntry) {
        apply(results: entry.results, days: entry.results.map(\.day), location: entry.location, stale: true)
    }

    private func cache(results: [PrayerFetchResult], location: ResolvedLocation) {
        guard let data = try? JSONEncoder().encode(CacheEntry(location: location, results: results)) else { return }
        cacheDefaults.set(data, forKey: cacheKey(location))
    }

    private func loadCache(for location: ResolvedLocation) -> Bool {
        guard let data = cacheDefaults.data(forKey: cacheKey(location)), let entry = try? JSONDecoder().decode(CacheEntry.self, from: data) else { return false }
        let calendar = calendar(for: location.timezone)
        let today = calendar.startOfDay(for: now())
        guard entry.location.id == location.id,
              entry.results.contains(where: { calendar.isDate($0.day.date, inSameDayAs: today) }) else { return false }
        updateDisplayCache(entry)
        return true
    }

    private func cacheKey(_ location: ResolvedLocation) -> String {
        "prayerCache.v2.\(location.id).\(settings.calculationSettings.cacheID)"
    }

    private func calendar(for timezone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timezone) ?? .gmt
        return calendar
    }

    private func timezoneDifference(_ timezone: TimeZone) -> String {
        let seconds = timezone.secondsFromGMT(for: now()) - TimeZone.current.secondsFromGMT(for: now())
        guard seconds != 0 else { return "" }
        let sign = seconds > 0 ? "+" : "-"
        let absolute = abs(seconds)
        let hours = absolute / 3_600
        let minutes = absolute % 3_600 / 60
        return minutes == 0 ? "\(sign)\(hours)h" : "\(sign)\(hours)h \(minutes)m"
    }
}

private struct CacheEntry: Codable {
    let location: ResolvedLocation
    let results: [PrayerFetchResult]
}

private extension PrayerCalculationSettings {
    var cacheID: String {
        let adjustments = self.adjustments.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue)=\($0.value)" }.joined(separator: ",")
        let iqama = iqamaOffsets.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue)=\($0.value)" }.joined(separator: ",")
        return "\(method.rawValue)-\(school)-\(highLatitudeRule.rawValue)-\(adjustments)-\(iqama)"
    }
}
