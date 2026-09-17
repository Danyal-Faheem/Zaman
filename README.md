# Zaman ☪️

A native macOS menu bar application for Islamic prayer times. Zaman can use your location or a saved city and displays Aladhan prayer times with countdown notifications.

![macOS](https://img.shields.io/badge/macOS-15.0%2B-blue)
![Swift](https://img.shields.io/badge/Swift-5.0-orange)
![License](https://img.shields.io/badge/license-MIT-green)

## ✨ Features

### 🌍 Smart Location Detection
- **Location Modes**: Choose Automatic with macOS location services or Fixed with a saved city
- **Searchable Cities**: Search with macOS MapKit and save the selected city's coordinates and timezone
- **Bundled Cities**: Includes a curated city list for quick selection and migration
- **Persistent Settings**: Your location choice is saved across app relaunches

### 🕌 Prayer Times
- **Six Daily Timings**: Fajr, Sunrise, Dhuhr, Asr, Maghrib, and Isha
- **Daily Timings**: Powered by the Aladhan API
- **Iqama Estimates**: Personal minute offsets after each prayer (except Sunrise)
- **Calculation Options**: Choose the Aladhan method, Asr school, high-latitude rule, and minute adjustments
- **Hijri Calendar**: Displays current Islamic date alongside Gregorian date

### ⏱️ Smart Countdown
- **Menu Bar Integration**: Prayer times display directly in your menu bar
- **Configurable Display**: Toggle Adhan and Iqama countdowns independently
- **Iqama Countdown**: Automatic countdown to Iqama after Adhan period
- **15-Minute Window**: Countdown appears when the next event is within 15 minutes

### 🔔 Notifications
- **Adhan Notifications**: Get notified when it's time for prayer
- **Iqama Notifications**: Separate notifications for congregation time
- **Customizable**: Enable/disable each notification type independently

### 🎨 User Interface
- **Native Design**: Beautiful, modern macOS interface with SwiftUI
- **Light/Dark Mode**: Icon adapts automatically to system appearance
- **Compact Popup**: Quick access to all prayer times and settings
- **Color-Coded Prayers**: Each prayer has its own distinctive color
- **Timezone Awareness**: Shows time difference when selecting different timezones
- **Offline Cache**: Keeps today and the next two calculated days available offline

### ⚙️ Settings
- **Display Options**: Control what appears in the menu bar
- **Notification Preferences**: Customize alert behavior
- **Launch at Login**: Start automatically when you log in
- **Quick Refresh**: Manually update prayer times anytime

## 📸 Screenshots

<div align="center">
  <img src="screenshots/menubar.jpg" alt="Menu Bar" width="300">
  <img src="screenshots/popup.jpg" alt="Popup View" width="300">
  <img src="screenshots/settings.jpg" alt="Settings" width="300">
</div>

## 🚀 Installation

### Requirements
- macOS 15.0 or later
- Location Services enabled (optional, for auto-detection)

### Build from Source
```bash
# Clone the repository
git clone https://github.com/Danyal-Faheem/Zaman.git
cd Zaman

# Open in Xcode
open Zaman.xcodeproj

# Build and run (⌘+R), or use the shared Zaman scheme
xcodebuild -project Zaman.xcodeproj -scheme Zaman -configuration Debug build
```

## 🌎 Supported Regions

### Middle East
UAE, Saudi Arabia, Qatar, Kuwait, Bahrain, Oman, Jordan, Lebanon, Syria, Iraq, Iran, Palestine, Yemen

### Europe
UK, France, Germany, Spain, Italy, Netherlands, Belgium, Sweden, Norway, Switzerland, and more

### North America
United States, Canada, Mexico, Cuba

### Asia
Pakistan, India, Bangladesh, Indonesia, Malaysia, Singapore, China, Japan, South Korea, and more

### Africa
Egypt, Morocco, Algeria, Tunisia, South Africa, Nigeria

### Oceania
Australia, New Zealand

## 📖 Usage

### First Launch
1. **Choose a location**: Use a saved city or select Automatic in Settings to request location access
2. **Configure Settings**: Set your calculation, notification, display, and Iqama estimate preferences

### Menu Bar
- **Icon Only**: Shows mosque icon when no prayer is imminent
- **With Countdown**: Displays "Prayer Adhan/Iqama in Xm" when within 15 minutes
- **During Adhan**: Shows "Prayer Adhan" for 60 seconds

### Popup Window
Click the menu bar icon to see:
- Current Hijri and Gregorian dates
- Your selected location with timezone difference
- Next upcoming prayer with countdown
- Complete list of today's prayer times
- Refresh and Settings buttons

### Settings
Access via the gear icon:
- **Location**: Use automatic Mac location or search and save a fixed city
- **Prayer calculation**: Select the Aladhan method, Asr school, high-latitude rule, and minute adjustments
- **Iqama estimates**: Set per-prayer minute offsets; these are estimates, not mosque schedules
- **Notifications**: Enable/disable Adhan and Iqama alerts
- **Display**: Show/hide countdowns in menu bar
- **General**: Launch at login preference

## 🛠️ Technology Stack

- **Language**: Swift 5.0
- **Framework**: SwiftUI
- **Architecture**: MVVM (Model-View-ViewModel)
- **API**: [Aladhan API](https://aladhan.com/prayer-times-api)
- **Location**: CoreLocation
- **Notifications**: UserNotifications framework
- **Persistence**: UserDefaults

## 🧪 Development Checks

The Xcode project includes native `ZamanTests` and `ZamanUITests` targets in the shared `Zaman` scheme:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild test -project Zaman.xcodeproj -scheme Zaman -destination 'platform=macOS'
```

The app uses the Aladhan API for online refreshes. It caches today and the next two calculated days for offline use; cached data can be stale. Iqama times are user-configured estimates. Free releases are ad-hoc signed and not notarized; macOS may show a first-open warning. Verify the published SHA-256 checksum before opening a downloaded DMG. If macOS blocks the app, use System Settings → Privacy & Security → Open Anyway after verifying the download ([Apple instructions](https://support.apple.com/en-gb/102445)).

To regenerate checked-in icon PNGs, install `rsvg-convert` locally and run `./scripts/generate-assets.sh`; CI only uses macOS's native `sips` command to validate their dimensions.

## 🗺️ Roadmap

- [ ] Widget support
- [ ] Prayer time history
- [ ] Multiple location bookmarks
- [ ] Export prayer times to calendar

## 🤝 Support This Project

If you find Zaman useful, consider supporting its development:

<a href="https://www.buymeacoffee.com/danyalfaheem" target="_blank">
  <img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="60">
</a>

Your support helps maintain and improve Zaman. Thank you! 🙏

## 🐛 Bug Reports & Feature Requests

Found a bug or have a feature idea? Please [open an issue](../../issues) with:
- Clear description of the issue/feature
- Steps to reproduce (for bugs)
- Expected vs actual behavior
- macOS version and app version
- Screenshots if applicable

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🙏 Acknowledgments

- Prayer times data provided by [Aladhan API](https://aladhan.com)
- Original Zaman mosque motif rendered from the checked-in SVG source
- Inspired by the Muslim community's need for accessible prayer time tools

## 📮 Contact

- **Issues**: [GitHub Issues](../../issues)
- **Email**: danaylfaheem@gmail.com

---

<div align="center">
  Made with ❤️ for the Muslim community
  <br>
  <sub>© 2026 Danyal Faheem. All rights reserved.</sub>
</div>
