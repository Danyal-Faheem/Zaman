import Combine
import Foundation

enum APIError: Error, LocalizedError, Equatable {
    case invalidURL
    case networkError(String)
    case invalidResponse
    case decodingError(String)
    case noData
    case serverError(Int)
    case apiError(Int, String)
    case dateMismatch(expected: String, received: String)
    case metadataMissing
    case timezoneMismatch(expected: String, received: String)
    case methodMismatch(expected: Int, received: Int?)
    case invalidLocation
    case timingDateMismatch(expected: String, received: String)
    case timingsMissing(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: "Invalid prayer API URL."
        case .networkError(let message): "Network error: \(message)"
        case .invalidResponse: "The prayer API returned an invalid response."
        case .decodingError(let message): "Failed to parse prayer data: \(message)"
        case .noData: "No prayer data was received."
        case .serverError(let code): "Prayer API server error (\(code))."
        case .apiError(let code, let status): "Prayer API error (\(code)): \(status)"
        case .dateMismatch(let expected, let received): "Prayer data is for \(received), not \(expected)."
        case .metadataMissing: "Prayer API metadata is missing."
        case .timezoneMismatch(let expected, let received): "Prayer data uses \(received), not \(expected)."
        case .methodMismatch(let expected, let received): "Prayer data uses method \(received.map(String.init) ?? "unknown"), not \(expected)."
        case .invalidLocation: "The selected location is invalid."
        case .timingDateMismatch(let expected, let received): "Prayer time is for \(received), not \(expected)."
        case .timingsMissing(let name): "Prayer API did not return \(name)."
        }
    }
}

@MainActor
final class PrayerAPIService: ObservableObject {
    static let shared = PrayerAPIService()

    typealias DataLoader = (URLRequest) async throws -> (Data, URLResponse)

    @Published private(set) var countries: [Country] = []
    @Published private(set) var isLoading = false
    @Published private(set) var error: APIError?

    private let baseURL = URL(string: "https://api.aladhan.com/v1")!
    private let load: DataLoader

    init(loader: @escaping DataLoader = { request in
        try await URLSession.shared.data(for: request)
    }) {
        load = loader
    }

    func fetchCountriesAndCities() async throws -> [Country] {
        let values = getCountriesWithCities()
        countries = values
        return values
    }

    func fetchPrayerDays(location: ResolvedLocation, settings: PrayerCalculationSettings, from date: Date = Date(), count: Int = 3) async throws -> [PrayerFetchResult] {
        let calendar = calendar(for: location.timezone)
        var results: [PrayerFetchResult] = []
        for offset in 0..<max(1, count) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: date) else { continue }
            try Task.checkCancellation()
            results.append(try await fetchPrayerTimes(for: day, location: location, settings: settings))
        }
        return results
    }

    func fetchPrayerTimes(for date: Date, location: ResolvedLocation, settings: PrayerCalculationSettings) async throws -> PrayerFetchResult {
        guard location.latitude.isFinite, (-90...90).contains(location.latitude),
              location.longitude.isFinite, (-180...180).contains(location.longitude),
              TimeZone(identifier: location.timezone) != nil else {
            throw APIError.invalidLocation
        }
        let calendar = calendar(for: location.timezone)
        let requestedDate = calendar.dateComponents([.year, .month, .day], from: date)
        guard let requestDate = calendar.date(from: requestedDate) else { throw APIError.invalidURL }
        let dayString = Self.dayFormatter.string(from: requestDate, timezone: location.timezone)

        var components = URLComponents(url: baseURL.appendingPathComponent("timings/\(dayString)"), resolvingAgainstBaseURL: false)
        var query: [URLQueryItem] = [
            URLQueryItem(name: "latitude", value: String(format: "%.6f", location.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.6f", location.longitude)),
            URLQueryItem(name: "iso8601", value: "true"),
            URLQueryItem(name: "timezonestring", value: location.timezone),
            URLQueryItem(name: "school", value: String(settings.school)),
            URLQueryItem(name: "latitudeAdjustmentMethod", value: settings.highLatitudeRule.rawValue)
        ]
        if settings.method != .automatic {
            query.append(URLQueryItem(name: "method", value: String(settings.method.rawValue)))
        }
        components?.queryItems = query
        guard let url = components?.url else { throw APIError.invalidURL }

        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await load(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw APIError.networkError(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw APIError.serverError(http.statusCode) }
        guard !data.isEmpty else { throw APIError.noData }

        let result: AladhanResponse
        do {
            result = try JSONDecoder().decode(AladhanResponse.self, from: data)
        } catch {
            throw APIError.decodingError(error.localizedDescription)
        }
        guard result.code == 200, result.status.caseInsensitiveCompare("OK") == .orderedSame else {
            throw APIError.apiError(result.code, result.status)
        }
        guard let meta = result.data.meta, let timezone = meta.timezone, let method = meta.method else {
            throw APIError.metadataMissing
        }
        guard timezone == location.timezone else {
            throw APIError.timezoneMismatch(expected: location.timezone, received: timezone)
        }
        guard settings.method == .automatic || method.id == settings.method.rawValue else {
            throw APIError.methodMismatch(expected: settings.method.rawValue, received: method.id)
        }
        let receivedDate = result.data.date.gregorian?.date ?? ""
        guard receivedDate == dayString else {
            throw APIError.dateMismatch(expected: dayString, received: receivedDate)
        }

        let prayerTimes = try parseTimings(result.data.timings, date: requestDate, timezone: timezone, settings: settings)
        return PrayerFetchResult(
            day: PrayerDay(date: requestDate, prayerTimes: prayerTimes),
            hijriDate: formatHijriDate(result.data.date.hijri),
            methodName: method.name,
            methodID: method.id,
            timezone: timezone,
            fetchedAt: Date(),
            isStale: false
        )
    }

    private func parseTimings(_ timings: AladhanTimings, date: Date, timezone: String, settings: PrayerCalculationSettings) throws -> [PrayerTime] {
        let values: [(PrayerType, String)] = [
            (.fajr, timings.Fajr), (.sunrise, timings.Sunrise), (.dhuhr, timings.Dhuhr),
            (.asr, timings.Asr), (.maghrib, timings.Maghrib), (.isha, timings.Isha)
        ]
        let calendar = calendar(for: timezone)
        let followingDate = calendar.date(byAdding: .day, value: 1, to: date)
        return try values.map { type, value in
            guard let adhan = parseISO8601(value) else { throw APIError.timingsMissing(type.rawValue) }
            let isExpectedDate = calendar.isDate(adhan, inSameDayAs: date)
            let isOvernightIsha = type == .isha && followingDate.map { calendar.isDate(adhan, inSameDayAs: $0) } == true
            guard isExpectedDate || isOvernightIsha else {
                throw APIError.timingDateMismatch(
                    expected: Self.dayFormatter.string(from: date, timezone: timezone),
                    received: Self.dayFormatter.string(from: adhan, timezone: timezone)
                )
            }
            let adjusted = adhan.addingTimeInterval(TimeInterval(settings.adjustments[type, default: 0] * 60))
            let iqama = type.hasIqama
                ? calendar.date(byAdding: .minute, value: settings.iqamaOffsets[type, default: 0], to: adjusted)
                : nil
            return PrayerTime(type: type, adhanTime: adjusted, iqamaTime: iqama)
        }
    }

    private func parseISO8601(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value) ?? {
            formatter.formatOptions = [.withInternetDateTime]
            return formatter.date(from: value)
        }()
    }

    private func calendar(for timezone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timezone) ?? .gmt
        return calendar
    }

    private func formatHijriDate(_ hijri: HijriDate) -> String {
        "\(hijri.day) \(hijri.month.en) \(hijri.year)H"
    }

    private static let dayFormatter: LocalDayFormatter = .init()
}

private struct LocalDayFormatter {
    func string(from date: Date, timezone: String) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: timezone)
        formatter.dateFormat = "dd-MM-yyyy"
        return formatter.string(from: date)
    }
}
