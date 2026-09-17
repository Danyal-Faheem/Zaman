//
//  ContentView.swift
//  Zaman
//
//  Created by Danyal Faheem on 25/01/2026.
//

import SwiftUI
import Foundation

struct ContentView: View {
    @StateObject private var viewModel: PrayerTimesViewModel
    @ObservedObject private var settings: SettingsManager
    private let notificationManager: NotificationManager
    private let locationManager: LocationManager

    init() {
        if AppDelegate.isUITesting {
            let fixture = Self.makeFixture()
            _viewModel = StateObject(wrappedValue: fixture.viewModel)
            _settings = ObservedObject(wrappedValue: fixture.settings)
            notificationManager = fixture.notificationManager
            locationManager = fixture.locationManager
        } else {
            let settings = SettingsManager.shared
            let notificationManager = NotificationManager.shared
            _viewModel = StateObject(wrappedValue: PrayerTimesViewModel())
            _settings = ObservedObject(wrappedValue: settings)
            self.notificationManager = notificationManager
            locationManager = .shared
        }
    }
    
    var body: some View {
        MenuBarPopupView(viewModel: viewModel, settings: settings, notificationManager: notificationManager, locationManager: locationManager)
    }

    private static func makeFixture() -> (viewModel: PrayerTimesViewModel, settings: SettingsManager, notificationManager: NotificationManager, locationManager: LocationManager) {
        let defaults = UserDefaults(suiteName: "ZamanUITesting")!
        defaults.removePersistentDomain(forName: "ZamanUITesting")
        let settings = SettingsManager(userDefaults: defaults, reconcileLoginStatus: false, allowLoginServiceChanges: false)
        let notificationManager = NotificationManager(checkAuthorizationOnInit: false)
        let locationManager = LocationManager()
        let now = Date()
        let apiService = PrayerAPIService(loader: { _ in throw APIError.networkError("Fixture network disabled") })
        let location = ResolvedLocation(latitude: 25.2048, longitude: 55.2708, label: "Dubai", timezone: "Asia/Dubai")
        settings.setFixedLocation(location)
        let city = City(id: "fixture-dubai", name: "Dubai", countryCode: "AE", timezone: location.timezone, latitude: location.latitude, longitude: location.longitude)
        let country = Country(id: "AE", name: "United Arab Emirates", cities: [city])
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: now)
        let prayers = [
            PrayerTime(type: .fajr, adhanTime: now.addingTimeInterval(15 * 60), iqamaTime: now.addingTimeInterval(40 * 60)),
            PrayerTime(type: .sunrise, adhanTime: now.addingTimeInterval(90 * 60), iqamaTime: nil),
            PrayerTime(type: .dhuhr, adhanTime: now.addingTimeInterval(4 * 3600), iqamaTime: now.addingTimeInterval(4 * 3600 + 20 * 60)),
            PrayerTime(type: .asr, adhanTime: now.addingTimeInterval(8 * 3600), iqamaTime: now.addingTimeInterval(8 * 3600 + 20 * 60)),
            PrayerTime(type: .maghrib, adhanTime: now.addingTimeInterval(12 * 3600), iqamaTime: now.addingTimeInterval(12 * 3600 + 5 * 60)),
            PrayerTime(type: .isha, adhanTime: now.addingTimeInterval(14 * 3600), iqamaTime: now.addingTimeInterval(14 * 3600 + 20 * 60))
        ]
        let viewModel = PrayerTimesViewModel(
            apiService: apiService, settings: settings, locationManager: locationManager,
            notificationManager: notificationManager, cacheDefaults: defaults, now: { now }, autoStart: false
        )
        viewModel.countries = [country]
        viewModel.selectedCountry = country
        viewModel.selectedCountryCode = country.id
        viewModel.selectedCity = city
        viewModel.selectedCityName = city.name
        viewModel.selectedLocation = location
        viewModel.locationMode = .fixed
        viewModel.prayerTimes = prayers
        viewModel.prayerDays = [PrayerDay(date: start, prayerTimes: prayers)]
        viewModel.currentHijriDate = "10 Ramadan 1447H"
        viewModel.currentMethodName = "Fixture schedule"
        settings.lastFetchDate = now
        viewModel.nextPrayer = prayers[0]
        viewModel.upcomingEvent = UpcomingEvent(type: .adhan(.fajr), time: prayers[0].adhanTime)
        return (viewModel, settings, notificationManager, locationManager)
    }
}

#Preview {
    ContentView()
}
