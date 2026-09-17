import SwiftUI
import AppKit

struct MenuBarPopupView: View {
    @ObservedObject var viewModel: PrayerTimesViewModel
    @ObservedObject private var settings: SettingsManager
    private let notificationManager: NotificationManager
    private let locationManager: LocationManager
    @State private var showSettings = false

    init(viewModel: PrayerTimesViewModel, settings: SettingsManager = .shared, notificationManager: NotificationManager = .shared, locationManager: LocationManager = .shared) {
        self.viewModel = viewModel
        _settings = ObservedObject(wrappedValue: settings)
        self.notificationManager = notificationManager
        self.locationManager = locationManager
    }

    private var selectedTimezone: TimeZone {
        if let identifier = viewModel.selectedLocation?.timezone, let timezone = TimeZone(identifier: identifier) { return timezone }
        if let identifier = settings.selectedLocation?.timezone, let timezone = TimeZone(identifier: identifier) { return timezone }
        if let city = viewModel.selectedCity, let timezone = TimeZone(identifier: city.timezone) { return timezone }
        return .current
    }

    var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider()
            locationSelector
            if let error = viewModel.error { statusBanner(error, isError: true) }
            else if viewModel.isStale { statusBanner("Offline — showing cached prayer times", isError: false) }
            Divider()
            nextPrayerView
            Divider()
            prayerTimesListView
            Divider()
            footerView
        }
        .frame(width: 320)
        .background(.regularMaterial)
        .sheet(isPresented: $showSettings) {
            SettingsView(
                onSelectLocation: { viewModel.selectResolvedLocation($0) },
                onRetryLocation: { viewModel.setAutomaticLocation() },
                settings: settings,
                notificationManager: notificationManager,
                locationManager: locationManager
            )
        }
    }

    private var headerView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Zaman").font(.headline.weight(.semibold))
                if !viewModel.hijriDate.isEmpty { Text(viewModel.hijriDate).font(.caption).foregroundStyle(.secondary) }
                Text(viewModel.gregorianDate).font(.caption2).foregroundStyle(.secondary)
                if let last = viewModel.lastUpdated ?? settings.lastFetchDate {
                    Text("Updated \(last.formatted(.relative(presentation: .named)))")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if let method = viewModel.currentMethodName {
                    Text("Method: \(method)").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Settings", systemImage: "gearshape.fill") { showSettings = true }
                .labelStyle(.iconOnly).buttonStyle(.plain).help("Settings")
                .accessibilityLabel("Open settings")
                .keyboardShortcut(",", modifiers: .command)
        }.padding()
    }

    private var locationSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: settings.locationMode == .automatic ? "location.fill" : "mappin.and.ellipse")
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.selectedLocation?.label ?? settings.selectedLocation?.label ?? viewModel.currentLocationText).font(.subheadline.weight(.medium))
                    Text(selectedTimezone.identifier).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
            }
            if settings.legacyLocationMigrationNeeded {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill").foregroundStyle(Color.accentColor).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Choose how Zaman should determine your location.").font(.caption)
                        Button("Choose location mode") { showSettings = true }
                            .buttonStyle(.link).font(.caption.weight(.medium))
                    }
                    Spacer()
                }
                .padding(8)
                .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            }
            if settings.locationMode == .fixed {
                Button("Change city…") { showSettings = true }
                    .buttonStyle(.borderless).accessibilityLabel("Change city")
            } else {
                Text("Automatic location").font(.caption).foregroundStyle(.secondary)
            }
        }.padding()
    }

    private var nextPrayerView: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let nextPrayer = viewModel.nextPrayer {
                let upcoming = UpcomingEvent(type: .adhan(nextPrayer.type), time: nextPrayer.adhanTime)
                HStack(spacing: 10) {
                    Image(systemName: upcoming.prayerType.icon).font(.title2).foregroundStyle(prayerColor(for: upcoming.prayerType)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(upcoming.isIqama ? "Next Iqama" : "Next prayer").font(.caption).foregroundStyle(.secondary)
                        Text(upcoming.prayerType.rawValue).font(.title3.weight(.semibold))
                        Text(upcoming.formattedTimeRemaining()).font(.title2.weight(.bold)).foregroundStyle(Color.accentColor)
                    }
                    Spacer()
                    Text(upcoming.isIqama ? "Iqama" : "Adhan").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
            } else {
                if let fajr = tomorrowFajr {
                    HStack {
                        Label("Tomorrow’s Fajr", systemImage: "sunrise.fill").font(.subheadline)
                        Spacer()
                        Text(fajr.formattedAdhanTime(in: selectedTimezone)).font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                } else {
                    Label("Next prayer unavailable", systemImage: "clock.badge.exclamationmark").font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }.padding().background(.thickMaterial)
    }

    private var prayerTimesListView: some View {
        VStack(spacing: 0) {
            if viewModel.isLoading && viewModel.prayerTimes.isEmpty {
                ProgressView("Loading prayer times…").padding()
            } else if viewModel.prayerTimes.isEmpty {
                Label("Prayer times unavailable", systemImage: "wifi.slash").font(.subheadline).foregroundStyle(.secondary).padding()
            } else {
                ForEach(viewModel.prayerTimes) { prayer in
                    PrayerTimeRow(prayerTime: prayer, nextPrayer: viewModel.nextPrayer, timezone: selectedTimezone)
                    if prayer.type != .isha { Divider().padding(.horizontal) }
                }
            }
        }.padding(.vertical, 8)
    }

    private var footerView: some View {
        HStack {
            Button("Refresh", systemImage: "arrow.clockwise") { Task { await viewModel.fetchPrayerTimes() } }
                .labelStyle(.titleAndIcon).buttonStyle(.plain).foregroundStyle(.secondary)
                .disabled(viewModel.isLoading).accessibilityLabel("Refresh prayer times")
                .keyboardShortcut("r", modifiers: .command)
            Spacer()
            Button("Quit", systemImage: "power") { NSApplication.shared.terminate(nil) }
                .labelStyle(.titleAndIcon).buttonStyle(.plain).foregroundStyle(.secondary)
                .accessibilityLabel("Quit Zaman")
        }.font(.caption).padding()
    }

    private func statusBanner(_ message: String, isError: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "wifi.slash").foregroundStyle(.orange)
            Text(message).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Retry") { Task { await viewModel.fetchPrayerTimes() } }.font(.caption).buttonStyle(.borderless)
        }.padding(.horizontal).padding(.vertical, 8).accessibilityElement(children: .combine)
    }

    private var tomorrowFajr: PrayerTime? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = selectedTimezone
        let today = calendar.startOfDay(for: Date())
        return viewModel.prayerDays.first(where: { $0.date > today })?.prayerTimes.first(where: { $0.type == .fajr })
    }

    private func prayerColor(for type: PrayerType) -> Color {
        switch type { case .fajr: .indigo; case .sunrise: .orange; case .dhuhr: .yellow; case .asr: .orange; case .maghrib: .pink; case .isha: .purple }
    }
}

struct PrayerTimeRow: View {
    let prayerTime: PrayerTime
    let nextPrayer: PrayerTime?
    var timezone: TimeZone = .current

    private var isNextPrayer: Bool { nextPrayer?.id == prayerTime.id }
    private var isPassed: Bool { prayerTime.adhanTime < Date() && (prayerTime.iqamaTime ?? .distantPast) < Date() }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: prayerTime.type.icon).font(.title3).foregroundStyle(iconColor).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(prayerTime.type.rawValue).font(.subheadline.weight(isNextPrayer ? .semibold : .regular))
                    if isNextPrayer { Text("NEXT").font(.caption2.weight(.bold)).foregroundStyle(Color.accentColor).accessibilityLabel("Next prayer") }
                    if isPassed { Text("Passed").font(.caption2).foregroundStyle(.secondary) }
                }
                if let iqama = prayerTime.formattedIqamaTime(in: timezone) { Text("Iqama: \(iqama)").font(.caption2).foregroundStyle(.secondary) }
            }
            Spacer()
            Text(prayerTime.formattedAdhanTime(in: timezone)).font(.subheadline.weight(isNextPrayer ? .semibold : .regular)).monospacedDigit()
        }
        .padding(.horizontal).padding(.vertical, 8)
        .background(isNextPrayer ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(prayerTime.type.rawValue), \(prayerTime.formattedAdhanTime(in: timezone))\(isNextPrayer ? ", next prayer" : "")\(isPassed ? ", passed" : "")")
        .accessibilityIdentifier("prayer-row-\(prayerTime.type.rawValue.lowercased())")
    }

    private var iconColor: Color { isPassed ? .secondary : prayerColor }
    private var prayerColor: Color {
        switch prayerTime.type { case .fajr: .indigo; case .sunrise: .orange; case .dhuhr: .yellow; case .asr: .orange; case .maghrib: .pink; case .isha: .purple }
    }
}

#Preview { MenuBarPopupView(viewModel: PrayerTimesViewModel()) }
