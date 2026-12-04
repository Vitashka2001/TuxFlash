# Development

## Requirements

- macOS 13 or later
- Swift 5.9+ — either Xcode 15+ or just the Command Line Tools (`xcode-select --install`)
- Optional: [XcodeGen](https://github.com/yonaskolb/XcodeGen) to regenerate the Xcode project

There are no third-party dependencies.

## Building

| Goal | Command |
|---|---|
| Quick debug run | `swift build && .build/debug/TuxFlash` |
| Signed universal `.app` | `./scripts/build-app.sh` → `build/TuxFlash.app` |
| `.dmg` + `.zip` for distribution | `./scripts/make-dmg.sh` (add `--rebuild` to rebuild the app) |
| Xcode build | `xcodebuild -scheme TuxFlash -configuration Release build` |

`TuxFlash.xcodeproj` is generated from `project.yml`; after adding, moving or removing files run
`xcodegen generate` and commit the result. `Package.swift` exists so that everything also builds with the
Command Line Tools alone.

A bare `.build/debug/TuxFlash` is not an app bundle: system notifications do not work and the interface is
shown with the Ukrainian source strings unless the localizations are copied next to it
(`cp -R TuxFlash/Resources/*.lproj .build/debug/`).

### Signing and notarization

Both scripts sign with an ad-hoc signature by default. For a release that opens without the Gatekeeper
warning, use a Developer ID certificate and a notarytool profile:

```sh
xcrun notarytool store-credentials tuxflash-notary   # once: Apple ID, team, app-specific password
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE=tuxflash-notary \
./scripts/make-dmg.sh --rebuild
```

The app needs no entitlements: the sandbox is off (raw disk access is impossible inside it) and the
hardened runtime is on.

## Tests

```sh
swift test                      # unit tests (needs Xcode: XCTest is not part of the Command Line Tools)
xcodebuild -scheme TuxFlash test
python3 scripts/check-strings.py   # every UI string has an English translation
```

The unit tests cover disk filtering, volume labels, byte formatting, `diskutil` argument quoting, block
planning, throughput/ETA, image inspection (synthetic ISO images), writing and verification against
temporary files, error mapping, and the `authopen` file-descriptor handover (on a temporary file).
Anything that needs a real USB stick is in the [manual test plan](TESTING.md).

CI (`.github/workflows/ci.yml`) runs the build, the tests and the string check on every push and pull request.

## Releasing

1. Update `MARKETING_VERSION` in `project.yml` and add a section to `CHANGELOG.md`.
2. `xcodegen generate`, commit.
3. Tag and push: `git tag v0.2.0 && git push origin v0.2.0`.

`.github/workflows/release.yml` checks that the tag matches `MARKETING_VERSION` and that the changelog has a
section for it, runs the tests and the string check, then builds the universal app (`REQUIRE_UNIVERSAL=1`), the `.dmg`, the `.zip` and `SHA256SUMS.txt`
and publishes them as a GitHub release with the changelog section as release notes.

## Project layout

```
TuxFlash/
  App/        app entry, AppState (all business flow), write/format jobs, exclusive disk access
  Disks/      DiskArbitration monitor and filter, system-disk detection, diskutil, mount blocking,
              USB unplug watcher, format options and label rules
  Writer/     authopen file-descriptor handover, block planning, image writer/verifier,
              SHA-256, image inspection (ISO 9660 / MBR / GPT, Windows detection)
  Support/    log, errors, process runner, cancellation, throughput, sleep assertion,
              notifications, localization helper and language setting
  UI/         SwiftUI views: main window, drawers, guide window, shared components
  Resources/  en.lproj / uk.lproj
TuxFlashTests/  unit tests
scripts/        build-app.sh, make-dmg.sh, check-strings.py, make-icon.swift
docs/           this file, test plan, original specification (Ukrainian), screenshots
```

## Conventions

- Code, identifiers and comments are in English; the UI is localized.
- SwiftUI view state uses `State(initialValue:)` instead of the `@State` macro, so the project builds
  with the Command Line Tools, which lack the SwiftUI macro plugins.
- Views hold no business logic — it lives in `AppState` and the Disks / Writer modules.

## Localization

The Ukrainian texts are the keys; the English translation is in
`TuxFlash/Resources/en.lproj/Localizable.strings` (`uk.lproj` is intentionally empty).

- In code use SwiftUI literals (`Text("…")`, `Button("…")`, `.help(L("…"))`) or `L("Текст %@", value)`.
  Never interpolate into a key — use `%@` placeholders.
- The guide's long-form text lives in both languages side by side in `UI/GuideContent.swift`.
- `python3 scripts/check-strings.py` fails on untranslated or non-localized strings
  (`--list` prints all keys).

By default the app follows the system: Ukrainian when it comes before English in the preferred languages,
English otherwise (the development region). An explicit choice (English / Ukrainian / system) is stored by
`AppLanguage` and applied through `AppleLanguages` in the app's own defaults domain at launch.

## Debug switches

Debug builds only (`.build/debug/TuxFlash`), set as environment variables:

| Variable | Effect |
|---|---|
| `TUXFLASH_DEBUG_APPEARANCE=light\|dark` | force the appearance |
| `TUXFLASH_DEBUG_MODE=format` | start in format mode |
| `TUXFLASH_DEBUG_DRAWERS=log,advanced\|none` | which drawers are open |
| `TUXFLASH_DEBUG_OPEN_GUIDE=1` | open the guide window |
| `TUXFLASH_DEBUG_FORCE_HOVER=1` | show every hover effect at once |
| `TUXFLASH_DEBUG_DEMO=1` | toggle drawers, mode and the guide sidebar every 2 s (animation captures) |
| `TUXFLASH_DEBUG_DUMP_MENU=1` | print the app menu to stderr |
| `TUXFLASH_DEBUG_DISK_IMAGES=1` | list attached disk images (`hdiutil attach`) as USB sticks |
| `TUXFLASH_DEBUG_RETINA=1` | move the windows to a 2x screen (README screenshots) |
| `TUXFLASH_DEBUG_SCREEN_HEIGHT=700` | pretend the screen is that tall (the log list shrinks to fit) |

For a one-off language: `.build/debug/TuxFlash -AppleLanguages '(uk)'`.

The app icon is drawn by `swift scripts/make-icon.swift`.
