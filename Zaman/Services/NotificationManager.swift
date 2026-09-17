import Combine
import Foundation
import UserNotifications

@MainActor
final class NotificationManager: ObservableObject {
    static let shared = NotificationManager()

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var isAuthorized = false
    @Published private(set) var error: String?

    private var scheduleGeneration = 0
    private var reconcileTask: Task<Void, Never>?
    private let center: UNUserNotificationCenter
    private let checkOnInit: Bool
    private let schedulingEnabled: Bool
    private let addRequest: (UNNotificationRequest, @escaping (Error?) -> Void) -> Void
    private let removePending: () -> Void
    private let removeDelivered: () -> Void

    init(
        center: UNUserNotificationCenter = .current(),
        checkAuthorizationOnInit: Bool = true,
        addRequest: ((UNNotificationRequest, @escaping (Error?) -> Void) -> Void)? = nil,
        removePending: (() -> Void)? = nil,
        removeDelivered: (() -> Void)? = nil,
        authorizationOverride: Bool? = nil
    ) {
        self.center = center
        checkOnInit = checkAuthorizationOnInit
        schedulingEnabled = checkAuthorizationOnInit || authorizationOverride != nil
        isAuthorized = authorizationOverride ?? false
        self.addRequest = addRequest ?? { request, completion in center.add(request, withCompletionHandler: completion) }
        self.removePending = removePending ?? { center.removeAllPendingNotificationRequests() }
        self.removeDelivered = removeDelivered ?? { center.removeAllDeliveredNotifications() }
        if checkOnInit { refreshAuthorization() }
    }

    func requestAuthorization() async -> Bool {
        guard checkOnInit else { return false }
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            refreshAuthorization()
            return granted
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func refreshAuthorization() {
        guard checkOnInit else { return }
        center.getNotificationSettings { [weak self] settings in
            let status = settings.authorizationStatus
            Task { @MainActor [weak self] in
                self?.authorizationStatus = status
                self?.isAuthorized = status == .authorized || status == .provisional
            }
        }
    }

    func scheduleNotifications(for days: [PrayerDay], settings: SettingsManager, locationID: String, now: Date = Date()) {
        schedule(
            days: days,
            adhanEnabled: settings.adhanNotificationsEnabled,
            iqamaEnabled: settings.iqamaNotificationsEnabled,
            locationID: locationID,
            now: now
        )
    }

    private func schedule(days: [PrayerDay], adhanEnabled: Bool, iqamaEnabled: Bool, locationID: String, now: Date) {
        scheduleGeneration += 1
        let generation = scheduleGeneration
        guard schedulingEnabled else { return }
        let events = days.flatMap { day in
            day.prayerTimes.flatMap { prayer -> [(PrayerType, Date, Bool)] in
                guard prayer.type != .sunrise else { return [] }
                var values: [(PrayerType, Date, Bool)] = []
                if adhanEnabled { values.append((prayer.type, prayer.adhanTime, false)) }
                if let iqama = prayer.iqamaTime, iqamaEnabled { values.append((prayer.type, iqama, true)) }
                return values
            }
        }

        let requests = events.compactMap { prayer, time, isIqama -> UNNotificationRequest? in
            guard time > now else { return nil }
            let event = NotificationEvent(prayer: prayer, time: time, isIqama: isIqama, locationID: locationID)
            let content = UNMutableNotificationContent()
            content.title = "\(prayer.rawValue) \(isIqama ? "Iqama" : "Adhan")"
            content.body = isIqama ? "It's time for \(prayer.rawValue) Iqama" : "It's time for \(prayer.rawValue) prayer"
            content.sound = .default
            content.categoryIdentifier = "PRAYER_TIME"
            return UNNotificationRequest(
                identifier: event.identifier,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: Self.utcComponents(for: time), repeats: false)
            )
        }
        enqueue { [weak self] in
            guard let self, self.scheduleGeneration == generation else { return }
            self.removePending()
            guard self.isAuthorized else { return }
            var firstError: Error?
            for request in requests {
                guard self.scheduleGeneration == generation else { return }
                if let error = await self.add(request) {
                    firstError = firstError ?? error
                }
            }
            guard self.scheduleGeneration == generation else { return }
            self.error = firstError?.localizedDescription
        }
    }

    func scheduleNotifications(for prayerTimes: [PrayerTime], settings: SettingsManager) {
        scheduleNotifications(
            for: [PrayerDay(date: Date(), prayerTimes: prayerTimes)],
            settings: settings,
            locationID: "legacy"
        )
    }

    func removeAllNotifications() {
        scheduleGeneration += 1
        guard schedulingEnabled else { return }
        enqueue { [weak self] in
            guard let self else { return }
            self.removePending()
            self.removeDelivered()
        }
    }

    private func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        let previous = reconcileTask
        reconcileTask = Task { @MainActor [weak self] in
            await previous?.value
            guard self != nil else { return }
            await operation()
        }
    }

    private func add(_ request: UNNotificationRequest) async -> Error? {
        await withCheckedContinuation { continuation in
            addRequest(request) { error in
                continuation.resume(returning: error)
            }
        }
    }

    static func utcComponents(for date: Date) -> DateComponents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        components.calendar = calendar
        components.timeZone = .gmt
        return components
    }

}

private struct NotificationEvent {
    let prayer: PrayerType
    let time: Date
    let isIqama: Bool
    let locationID: String

    var identifier: String {
        let stamp = Int(time.timeIntervalSince1970)
        return "zaman.\(locationID).\(prayer.rawValue).\(isIqama ? "iqama" : "adhan").\(stamp)"
    }
}
