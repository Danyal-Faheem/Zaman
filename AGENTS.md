# Repository Guidelines

## Repository Layout

`Zaman/` is the macOS SwiftUI application. Keep models in `Models/`, bundled city data in `Data/`, system and API integrations in `Services/`, state coordination in `ViewModels/`, and screens in `Views/`. Resources and entitlements are under `Zaman/Assets.xcassets/`, `Info.plist`, and `Zaman.entitlements`. `ZamanTests/` and `ZamanUITests/` contain test source files, but the Xcode project currently defines only the `Zaman` application target; add and wire test targets before relying on them.

## Development and Build Commands

Open the project with:

```bash
open Zaman.xcodeproj
```

Build the app with:

```bash
xcodebuild -project Zaman.xcodeproj -scheme Zaman -configuration Debug build
```

The checked-in project was created with Xcode 26.2 and sets `MACOSX_DEPLOYMENT_TARGET = 26.2`. The README advertises macOS 14.0+, so verify your local toolchain and deployment requirements before building. The release workflow runs a Release build with `-derivedDataPath build` when a `v*` tag is pushed.

There is no configured runnable test suite, formatter, linter, or coverage threshold. After wiring test targets, run `xcodebuild test -scheme Zaman -destination 'platform=macOS'`; otherwise validate changes with an app build and manual checks in Xcode.

## Code and Test Conventions

Follow Swift API Design Guidelines and use four-space indentation. Use clear Swift naming: types and protocols use `UpperCamelCase`, methods and properties use `lowerCamelCase`, and Boolean names read as conditions such as `isLoading`. Group related declarations with `// MARK: -` sections. Keep SwiftUI views focused and move reusable behavior into the existing view models or services. Name XCTest methods descriptively with a `test...` prefix. For UI changes, manually check menu bar interactions and update relevant test coverage once test targets exist.

## Commits and Pull Requests

Use Conventional Commits, such as `fix(location): correct timezone handling` or `docs: update setup instructions`. Keep commits focused. Pull requests should describe the behavior change, identify its type, list validation performed and manual macOS testing, include screenshots for UI changes, update documentation when needed, and avoid sensitive data.
