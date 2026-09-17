import Foundation
import XCTest
import UserNotifications
@testable import Zaman

@MainActor
final class ZamanTests: XCTestCase {
    func testAutomaticMethodIsOmittedAndISO8601InstantsAreParsed() async throws {
        let json = """
        {
          "code": 200,
          "status": "OK",
          "data": {
            "timings": {
              "Fajr": "2026-09-17T05:00:00+04:00",
              "Sunrise": "2026-09-17T06:20:00+04:00",
              "Dhuhr": "2026-09-17T12:15:00+04:00",
              "Asr": "2026-09-17T15:30:00+04:00",
              "Maghrib": "2026-09-17T18:30:00+04:00",
              "Isha": "2026-09-17T19:45:00+04:00"
            },
            "date": {
              "gregorian": { "date": "17-09-2026" },
              "hijri": { "date": "05-04-1448", "format": "DD-MM-YYYY", "day": "05", "month": { "number": 4, "en": "Rabi al-Thani", "ar": "ربيع الثاني" }, "year": "1448" }
            },
            "meta": { "timezone": "Asia/Dubai", "method": { "id": 16, "name": "Dubai" } }
          }
        }
        """.data(using: .utf8)!
        var requestURL: URL?
        let service = PrayerAPIService { request in
            requestURL = request.url
            return (json, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let location = ResolvedLocation(latitude: 25.2048, longitude: 55.2708, label: "Dubai", timezone: "Asia/Dubai")
        let date = ISO8601DateFormatter().date(from: "2026-09-17T00:00:00+04:00")!

        let result = try await service.fetchPrayerTimes(for: date, location: location, settings: PrayerCalculationSettings())

        let query = URLComponents(url: requestURL!, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertNil(query.first(where: { $0.name == "method" }))
        XCTAssertEqual(query.first(where: { $0.name == "iso8601" })?.value, "true")
        XCTAssertEqual(result.methodID, 16)
        XCTAssertEqual(result.timezone, "Asia/Dubai")
        XCTAssertEqual(result.day.prayerTimes.count, 6)
        XCTAssertEqual(result.hijriDate, "05 Rabi al-Thani 1448H")
    }

    func testSettingsPersistLocationModeAndCoordinatesWithoutLoginSideEffects() {
        let suiteName = "ZamanTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = SettingsManager(userDefaults: defaults, reconcileLoginStatus: false, allowLoginServiceChanges: false)
        let location = ResolvedLocation(latitude: 27.7172, longitude: 85.3240, label: "Kathmandu", timezone: "Asia/Kathmandu")

        settings.setFixedLocation(location)
        XCTAssertEqual(settings.locationMode, .fixed)
        XCTAssertEqual(settings.selectedLocation, location)
        settings.setAutomaticLocation()
        XCTAssertEqual(settings.locationMode, .automatic)

        let reloaded = SettingsManager(userDefaults: defaults, reconcileLoginStatus: false, allowLoginServiceChanges: false)
        XCTAssertEqual(reloaded.locationMode, .automatic)
        XCTAssertEqual(reloaded.selectedLocation, location)
    }

    func testUpcomingPrayerIncludesTomorrowFajrWhenTodayIsComplete() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let settings = SettingsManager(userDefaults: UserDefaults(suiteName: "ZamanTests.\(UUID().uuidString)" )!, reconcileLoginStatus: false, allowLoginServiceChanges: false)
        let viewModel = PrayerTimesViewModel(
            apiService: PrayerAPIService(), settings: settings, locationManager: LocationManager(),
            notificationManager: NotificationManager(checkAuthorizationOnInit: false), now: { now }, autoStart: false
        )
        let todayIsha = PrayerTime(type: .isha, adhanTime: now.addingTimeInterval(-60), iqamaTime: nil)
        let tomorrowFajr = PrayerTime(type: .fajr, adhanTime: now.addingTimeInterval(8 * 3_600), iqamaTime: nil)
        viewModel.prayerDays = [
            PrayerDay(date: now, prayerTimes: [todayIsha]),
            PrayerDay(date: now.addingTimeInterval(86_400), prayerTimes: [tomorrowFajr])
        ]

        viewModel.updateUpcomingEvent()

        XCTAssertEqual(viewModel.nextPrayer?.type, .fajr)
        XCTAssertEqual(viewModel.nextPrayer?.adhanTime, tomorrowFajr.adhanTime)
    }

    func testNotificationUsesUTCComponentsAndUniqueDateIdentifier() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let components = NotificationManager.utcComponents(for: date)
        XCTAssertEqual(components.calendar?.identifier, .gregorian)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        XCTAssertEqual(calendar.date(from: components), date)
    }

    func testPrayerAPIRejectsInvalidCoordinatesBeforeLoading() async {
        var loaderCalled = false
        let service = PrayerAPIService { _ in
            loaderCalled = true
            throw APIError.networkError("unexpected request")
        }
        let location = ResolvedLocation(latitude: .nan, longitude: 55.0, label: "Invalid", timezone: "Asia/Dubai")

        do {
            _ = try await service.fetchPrayerTimes(for: Date(), location: location, settings: PrayerCalculationSettings())
            XCTFail("Expected invalid location")
        } catch let error as APIError {
            XCTAssertEqual(error, .invalidLocation)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertFalse(loaderCalled)
    }

    func testPrayerAPIRejectsExplicitMethodMismatch() async {
        let service = PrayerAPIService { request in
            (Self.apiResponse(methodID: 3), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let location = ResolvedLocation(latitude: 25.2048, longitude: 55.2708, label: "Dubai", timezone: "Asia/Dubai")
        var settings = PrayerCalculationSettings()
        settings.method = .dubai

        do {
            _ = try await service.fetchPrayerTimes(for: Self.dubaiDate, location: location, settings: settings)
            XCTFail("Expected method mismatch")
        } catch let error as APIError {
            XCTAssertEqual(error, .methodMismatch(expected: 16, received: 3))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testPrayerAPIRejectsTimingFromAnotherLocalDay() async {
        let service = PrayerAPIService { request in
            (Self.apiResponse(fajr: "2026-09-16T05:00:00+04:00"), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let location = ResolvedLocation(latitude: 25.2048, longitude: 55.2708, label: "Dubai", timezone: "Asia/Dubai")

        do {
            _ = try await service.fetchPrayerTimes(for: Self.dubaiDate, location: location, settings: PrayerCalculationSettings())
            XCTFail("Expected timing date mismatch")
        } catch let error as APIError {
            XCTAssertEqual(error, .timingDateMismatch(expected: "17-09-2026", received: "16-09-2026"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testPrayerAPIFetchesTodayAndFollowingTwoDays() async throws {
        let location = Self.dubaiLocation
        var requestedDays: [String] = []
        let service = PrayerAPIService { request in
            requestedDays.append(request.url!.lastPathComponent)
            return (Self.apiResponse(for: request.url!.lastPathComponent), Self.response(for: request.url!))
        }

        let results = try await service.fetchPrayerDays(
            location: location,
            settings: PrayerCalculationSettings(),
            from: Self.dubaiDate,
            count: 3
        )

        XCTAssertEqual(requestedDays, ["17-09-2026", "18-09-2026", "19-09-2026"])
        XCTAssertEqual(results.map { Self.dayFormatter.string(from: $0.day.date) }, requestedDays)
    }

    func testOfflineValidCacheRecoversAndClearsErrorAfterSuccess() async {
        let suiteName = "ZamanTests.cacheRecovery.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = Self.makeSettings(defaults: defaults, location: Self.dubaiLocation)
        let state = LoaderState()
        let service = PrayerAPIService { request in
            guard state.online else { throw APIError.networkError("offline") }
            return (Self.apiResponse(for: request.url!.lastPathComponent), Self.response(for: request.url!))
        }
        let viewModel = Self.makeViewModel(service: service, settings: settings, defaults: defaults)

        await viewModel.fetchPrayerTimes()
        XCTAssertFalse(viewModel.isStale)
        XCTAssertEqual(viewModel.prayerDays.count, 3)

        state.online = false
        await viewModel.refresh()
        XCTAssertTrue(viewModel.isStale)
        XCTAssertNotNil(viewModel.error)
        XCTAssertEqual(viewModel.prayerDays.count, 3)

        state.online = true
        await viewModel.refresh()
        XCTAssertFalse(viewModel.isStale)
        XCTAssertNil(viewModel.error)
        XCTAssertEqual(viewModel.prayerDays.count, 3)
    }

    func testCacheShowsCurrentDayAfterRolloverAndExpiresAfterWindow() async {
        let suiteName = "ZamanTests.cacheExpiry.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = Self.makeSettings(defaults: defaults, location: Self.dubaiLocation)
        let state = LoaderState()
        var currentDate = Self.dubaiDate
        let service = PrayerAPIService { request in
            guard state.online else { throw APIError.networkError("offline") }
            return (Self.apiResponse(for: request.url!.lastPathComponent), Self.response(for: request.url!))
        }
        let viewModel = Self.makeViewModel(service: service, settings: settings, defaults: defaults, now: { currentDate })

        await viewModel.fetchPrayerTimes()
        XCTAssertEqual(viewModel.prayerDays.count, 3)
        currentDate = Self.dubaiDate.addingTimeInterval(86_400)
        state.online = false
        await viewModel.refresh()

        XCTAssertFalse(viewModel.prayerTimes.isEmpty)
        XCTAssertTrue(viewModel.prayerTimes.allSatisfy {
            Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "Asia/Dubai")!, from: $0.adhanTime).day == 18
        })
        XCTAssertNotNil(viewModel.error)

        currentDate = Self.dubaiDate.addingTimeInterval(4 * 86_400)
        await viewModel.refresh()
        XCTAssertTrue(viewModel.prayerDays.isEmpty)
        XCTAssertTrue(viewModel.prayerTimes.isEmpty)
    }

    func testLatestRefreshWinsWhenLocationIsSuperseded() async {
        let suiteName = "ZamanTests.latestRefresh.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = Self.makeSettings(defaults: defaults, location: Self.dubaiLocation)
        let state = LoaderState()
        let service = PrayerAPIService { request in
            let isOldLocation = request.url!.query?.contains("latitude=25.204800") == true
            if isOldLocation && !state.delayedOldRequest {
                state.delayedOldRequest = true
                try? await Task.sleep(for: .milliseconds(150))
            }
            return (Self.apiResponse(for: request.url!.lastPathComponent), Self.response(for: request.url!))
        }
        let viewModel = Self.makeViewModel(service: service, settings: settings, defaults: defaults)
        let newLocation = ResolvedLocation(latitude: 24.4539, longitude: 54.3773, label: "Abu Dhabi", timezone: "Asia/Dubai")

        let oldRefresh = Task { @MainActor in await viewModel.fetchPrayerTimes() }
        for _ in 0..<100 where !state.delayedOldRequest { await Task.yield() }
        viewModel.selectResolvedLocation(newLocation)
        await oldRefresh.value
        for _ in 0..<100 { await Task.yield() }

        XCTAssertEqual(viewModel.selectedLocation, newLocation)
        XCTAssertEqual(viewModel.prayerDays.count, 3)
        XCTAssertNil(viewModel.error)
    }

    func testNextPrayerDoesNotDependOnCountdownSwitches() {
        let suiteName = "ZamanTests.nextPrayer.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = Self.makeSettings(defaults: defaults, location: Self.dubaiLocation)
        settings.showAdhanCountdown = false
        settings.showIqamaCountdown = false
        let now = Self.dubaiDate.addingTimeInterval(7 * 3_600)
        let viewModel = Self.makeViewModel(settings: settings, defaults: defaults, now: { now })
        let fajr = PrayerTime(type: .fajr, adhanTime: now.addingTimeInterval(3_600), iqamaTime: nil)
        viewModel.prayerDays = [PrayerDay(date: now, prayerTimes: [fajr])]

        viewModel.updateUpcomingEvent()

        XCTAssertEqual(viewModel.nextPrayer?.type, .fajr)
        XCTAssertNil(viewModel.upcomingEvent)
    }

    func testNotificationsUseUTCAndUniqueIdentifiersAcrossThreeDays() async {
        let suiteName = "ZamanTests.notifications.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = Self.makeSettings(defaults: defaults, location: Self.dubaiLocation)
        settings.adhanNotificationsEnabled = true
        settings.iqamaNotificationsEnabled = true
        var requests: [UNNotificationRequest] = []
        let manager = NotificationManager(
            checkAuthorizationOnInit: false,
            addRequest: { request, completion in
                requests.append(request)
                completion(nil)
            },
            removePending: {},
            removeDelivered: {},
            authorizationOverride: true
        )
        let days = (0..<3).map { offset in
            PrayerDay(date: Self.dubaiDate.addingTimeInterval(Double(offset) * 86_400), prayerTimes: [
                PrayerTime(type: .fajr, adhanTime: Self.dubaiDate.addingTimeInterval(Double(offset) * 86_400 + 3_600), iqamaTime: Self.dubaiDate.addingTimeInterval(Double(offset) * 86_400 + 5_100)),
                PrayerTime(type: .sunrise, adhanTime: Self.dubaiDate.addingTimeInterval(Double(offset) * 86_400 + 7_200), iqamaTime: nil)
            ])
        }

        manager.scheduleNotifications(for: days, settings: settings, locationID: Self.dubaiLocation.id, now: Self.dubaiDate)
        for _ in 0..<100 where requests.count < 6 { await Task.yield() }

        XCTAssertEqual(requests.count, 6)
        XCTAssertEqual(Set(requests.map(\.identifier)).count, requests.count)
        for request in requests {
            guard let trigger = try? XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger) else {
                XCTFail("Expected calendar notification trigger")
                continue
            }
            XCTAssertEqual(trigger.dateComponents.timeZone, TimeZone(secondsFromGMT: 0))
        }
    }

    func testDisablingNotificationsWhileAddIsInFlightLeavesNoPendingRequests() async {
        let suiteName = "ZamanTests.notificationsInflight.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = Self.makeSettings(defaults: defaults, location: Self.dubaiLocation)
        settings.adhanNotificationsEnabled = true
        var pending: [UNNotificationRequest] = []
        var addCount = 0
        var releaseFirst: (() -> Void)?
        let manager = NotificationManager(
            checkAuthorizationOnInit: false,
            addRequest: { request, completion in
                addCount += 1
                pending.append(request)
                if releaseFirst == nil {
                    releaseFirst = { completion(nil) }
                } else {
                    completion(nil)
                }
            },
            removePending: { pending.removeAll() },
            authorizationOverride: true
        )
        let days = [PrayerDay(date: Self.dubaiDate, prayerTimes: [
            PrayerTime(type: .fajr, adhanTime: Self.dubaiDate.addingTimeInterval(3_600), iqamaTime: nil)
        ])]

        manager.scheduleNotifications(for: days, settings: settings, locationID: Self.dubaiLocation.id, now: Self.dubaiDate)
        for _ in 0..<100 where releaseFirst == nil { await Task.yield() }
        settings.adhanNotificationsEnabled = false
        manager.scheduleNotifications(for: days, settings: settings, locationID: Self.dubaiLocation.id, now: Self.dubaiDate)
        releaseFirst?()
        for _ in 0..<100 { await Task.yield() }

        XCTAssertEqual(addCount, 1)
        XCTAssertTrue(pending.isEmpty)
    }

    private static let dubaiDate = ISO8601DateFormatter().date(from: "2026-09-17T00:00:00+04:00")!
    private static let dubaiLocation = ResolvedLocation(latitude: 25.2048, longitude: 55.2708, label: "Dubai", timezone: "Asia/Dubai")
    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Dubai")
        formatter.dateFormat = "dd-MM-yyyy"
        return formatter
    }()

    @MainActor
    private static func makeSettings(defaults: UserDefaults = UserDefaults(suiteName: "ZamanTests.\(UUID().uuidString)")!, location: ResolvedLocation) -> SettingsManager {
        let settings = SettingsManager(userDefaults: defaults, reconcileLoginStatus: false, allowLoginServiceChanges: false)
        settings.setFixedLocation(location)
        return settings
    }

    @MainActor
    private static func makeViewModel(
        service: PrayerAPIService? = nil,
        settings: SettingsManager,
        defaults: UserDefaults,
        now: @escaping () -> Date = { ISO8601DateFormatter().date(from: "2026-09-17T00:00:00+04:00")! }
    ) -> PrayerTimesViewModel {
        PrayerTimesViewModel(
            apiService: service ?? PrayerAPIService(),
            settings: settings,
            locationManager: LocationManager(),
            notificationManager: NotificationManager(checkAuthorizationOnInit: false),
            cacheDefaults: defaults,
            now: now,
            autoStart: false
        )
    }

    private static func response(for url: URL) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
    }

    private static func apiResponse(for day: String, methodID: Int = 16) -> Data {
        let isoDate = String(day.suffix(4)) + "-" + String(day.dropFirst(3).prefix(2)) + "-" + String(day.prefix(2))
        return """
        {"code":200,"status":"OK","data":{"timings":{"Fajr":"\(isoDate)T05:00:00+04:00","Sunrise":"\(isoDate)T06:20:00+04:00","Dhuhr":"\(isoDate)T12:15:00+04:00","Asr":"\(isoDate)T15:30:00+04:00","Maghrib":"\(isoDate)T18:30:00+04:00","Isha":"\(isoDate)T19:45:00+04:00"},"date":{"gregorian":{"date":"\(day)"},"hijri":{"date":"05-04-1448","day":"05","month":{"number":4,"en":"Rabi al-Thani","ar":"ربيع الثاني"},"year":"1448"}},"meta":{"timezone":"Asia/Dubai","method":{"id":\(methodID),"name":"Dubai"}}}}
        """.data(using: .utf8)!
    }

    private final class LoaderState {
        var online = true
        var delayedOldRequest = false
    }

    private static func apiResponse(
        fajr: String = "2026-09-17T05:00:00+04:00",
        methodID: Int = 16
    ) -> Data {
        """
        {
          "code": 200,
          "status": "OK",
          "data": {
            "timings": {
              "Fajr": "\(fajr)",
              "Sunrise": "2026-09-17T06:20:00+04:00",
              "Dhuhr": "2026-09-17T12:15:00+04:00",
              "Asr": "2026-09-17T15:30:00+04:00",
              "Maghrib": "2026-09-17T18:30:00+04:00",
              "Isha": "2026-09-17T19:45:00+04:00"
            },
            "date": {
              "gregorian": { "date": "17-09-2026" },
              "hijri": { "date": "05-04-1448", "format": "DD-MM-YYYY", "day": "05", "month": { "number": 4, "en": "Rabi al-Thani", "ar": "ربيع الثاني" }, "year": "1448" }
            },
            "meta": { "timezone": "Asia/Dubai", "method": { "id": \(methodID), "name": "Dubai" } }
          }
        }
        """.data(using: .utf8)!
    }
}
