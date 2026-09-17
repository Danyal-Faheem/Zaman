import Foundation

struct Country: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    var cities: [City] = []
}

struct City: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let countryCode: String
    let timezone: String
    let latitude: Double?
    let longitude: Double?

    init(id: String, name: String, countryCode: String, timezone: String, latitude: Double? = nil, longitude: Double? = nil) {
        self.id = id
        self.name = name
        self.countryCode = countryCode
        self.timezone = timezone
        self.latitude = latitude
        self.longitude = longitude
    }
}

struct ResolvedLocation: Codable, Hashable, Identifiable {
    let latitude: Double
    let longitude: Double
    let label: String
    let timezone: String

    var id: String {
        "\(latitude.rounded(toPlaces: 4)),\(longitude.rounded(toPlaces: 4)),\(timezone)"
    }
}

enum LocationMode: String, Codable, CaseIterable, Identifiable {
    case automatic
    case fixed

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum PrayerCalculationMethod: Int, Codable, CaseIterable, Identifiable {
    case automatic = -1
    case jafari = 0
    case karachi = 1
    case northAmerica = 2
    case muslimWorldLeague = 3
    case ummAlQura = 4
    case egypt = 5
    case tehran = 7
    case gulf = 8
    case kuwait = 9
    case qatar = 10
    case singapore = 11
    case turkey = 13
    case moonsighting = 15
    case dubai = 16

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .automatic: "Automatic"
        case .jafari: "Jafari"
        case .karachi: "Karachi"
        case .northAmerica: "North America"
        case .muslimWorldLeague: "Muslim World League"
        case .ummAlQura: "Umm al-Qura"
        case .egypt: "Egyptian Survey"
        case .tehran: "Tehran"
        case .gulf: "Gulf Region"
        case .kuwait: "Kuwait"
        case .qatar: "Qatar"
        case .singapore: "Singapore"
        case .turkey: "Turkey"
        case .moonsighting: "Moonsighting Committee"
        case .dubai: "Dubai"
        }
    }
}

enum HighLatitudeRule: String, Codable, CaseIterable, Identifiable {
    case middleOfTheNight = "1"
    case oneSeventh = "2"
    case angleBased = "3"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .middleOfTheNight: "Middle of the Night"
        case .oneSeventh: "One Seventh"
        case .angleBased: "Angle Based"
        }
    }
}

struct PrayerCalculationSettings: Codable, Hashable {
    var method: PrayerCalculationMethod = .automatic
    var school: Int = 0
    var highLatitudeRule: HighLatitudeRule = .middleOfTheNight
    var adjustments: [PrayerType: Int] = [:]
    var iqamaOffsets: [PrayerType: Int] = [
        .fajr: 25, .dhuhr: 20, .asr: 20, .maghrib: 5, .isha: 20
    ]

    var iqamaOffsetsAreEstimates: Bool { true }
}

struct AladhanResponse: Codable {
    let code: Int
    let status: String
    let data: AladhanData
}

struct AladhanData: Codable {
    let timings: AladhanTimings
    let date: AladhanDate
    let meta: AladhanMeta?
}

struct AladhanMeta: Codable {
    let timezone: String?
    let method: AladhanMethod?
}

struct AladhanMethod: Codable {
    let id: Int?
    let name: String?
}

struct AladhanDate: Codable {
    let gregorian: GregorianDate?
    let hijri: HijriDate
}

struct GregorianDate: Codable {
    let date: String?
}

struct HijriDate: Codable {
    let date: String
    let format: String?
    let day: String
    let month: HijriMonth
    let year: String
}

struct HijriMonth: Codable {
    let number: Int
    let en: String
    let ar: String
}

struct AladhanTimings: Codable {
    let Fajr: String
    let Sunrise: String
    let Dhuhr: String
    let Asr: String
    let Maghrib: String
    let Isha: String
}

enum PrayerType: String, CaseIterable, Identifiable, Codable {
    case fajr = "Fajr"
    case sunrise = "Sunrise"
    case dhuhr = "Dhuhr"
    case asr = "Asr"
    case maghrib = "Maghrib"
    case isha = "Isha"

    var id: String { rawValue }

    var arabicName: String {
        switch self {
        case .fajr: "الفجر"
        case .sunrise: "الشروق"
        case .dhuhr: "الظهر"
        case .asr: "العصر"
        case .maghrib: "المغرب"
        case .isha: "العشاء"
        }
    }

    var icon: String {
        switch self {
        case .fajr: "sunrise.fill"
        case .sunrise: "sun.horizon.fill"
        case .dhuhr: "sun.max.fill"
        case .asr: "sun.min.fill"
        case .maghrib: "sunset.fill"
        case .isha: "moon.stars.fill"
        }
    }

    var color: String { "\(rawValue)Color" }
    var hasIqama: Bool { self != .sunrise }
}

struct PrayerTime: Identifiable, Codable, Hashable {
    let type: PrayerType
    let adhanTime: Date
    let iqamaTime: Date?

    var id: String { "\(type.rawValue)-\(adhanTime.timeIntervalSince1970)" }
    var formattedAdhanTime: String { Self.format(adhanTime) }
    var formattedIqamaTime: String? { iqamaTime.map { Self.format($0) } }

    func formattedAdhanTime(in timezone: TimeZone, locale: Locale = .current) -> String {
        Self.format(adhanTime, timezone: timezone, locale: locale)
    }

    func formattedIqamaTime(in timezone: TimeZone, locale: Locale = .current) -> String? {
        iqamaTime.map { Self.format($0, timezone: timezone, locale: locale) }
    }

    private static func format(_ date: Date, timezone: TimeZone = .current, locale: Locale = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timezone
        formatter.dateFormat = DateFormatter.dateFormat(fromTemplate: "j:mm", options: 0, locale: locale) ?? "h:mm a"
        return formatter.string(from: date)
    }
}

struct PrayerDay: Codable, Hashable, Identifiable {
    let date: Date
    let prayerTimes: [PrayerTime]
    var id: Date { date }
}

struct PrayerFetchResult: Codable, Hashable {
    let day: PrayerDay
    let hijriDate: String
    let methodName: String?
    let methodID: Int?
    let timezone: String
    let fetchedAt: Date
    let isStale: Bool
}

struct UpcomingEvent {
    enum EventType {
        case adhan(PrayerType)
        case iqama(PrayerType)
    }

    let type: EventType
    let time: Date

    var displayName: String { "\(prayerType.rawValue) \(isIqama ? "Iqama" : "Adhan")" }

    var prayerType: PrayerType {
        switch type {
        case .adhan(let prayer), .iqama(let prayer): prayer
        }
    }

    var isIqama: Bool {
        if case .iqama = type { return true }
        return false
    }

    func timeRemaining(from now: Date = Date()) -> TimeInterval {
        time.timeIntervalSince(now)
    }

    func formattedTimeRemaining(from now: Date = Date()) -> String {
        let remaining = timeRemaining(from: now)
        guard remaining > 0 else { return "Now" }
        let minutes = Int(remaining) / 60
        guard minutes >= 60 else { return "\(minutes)m" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours)h" : "\(hours)h \(rest)m"
    }
}

private extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let power = pow(10, Double(places))
        return (self * power).rounded() / power
    }
}
