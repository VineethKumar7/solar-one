# Development

Flutter app for Android, tested with Flutter 3.41. Package `com.vineeth.solar_one`.

```bash
cd app
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --release --split-per-abi --target-platform android-arm64
```

Release builds use the key in `app/android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`; never in git). Without that file they are signed with the debug key. **Build public APKs from a fresh clone**, so nothing from `assets/private/` gets in.

The website is the folder `site/`: plain HTML and three.js, no build step. Every push to `main` publishes it. Try it locally: `python3 -m http.server -d site`.

## Where things are

| Path in `app/` | What |
|---|---|
| `lib/data/box.dart` | The user's system. Everything is calculated from this |
| `lib/data/compat.dart` | What fits, and the wiring plans |
| `lib/data/rig.dart` | One plan: parts, wires, steps |
| `lib/data/planner.dart` | How long the battery lasts |
| `lib/data/app_state.dart`, `store.dart` | Live values, settings, history (SQLite) |
| `lib/ble/`, `lib/protocol/` | Bluetooth and the two protocols |
| `lib/ui/` | Pages. `system.dart` asks the setup questions |
| `assets/model/connect/` | 3D view (three.js), loaded from the app only |
| `assets/private/` | Your own defaults and 3D model, ignored by git |

```mermaid
flowchart LR
  Setup[Setup questions] --> Box[BoxSetup]
  Box --> Compat[Rules: compat.dart]
  Compat --> Rig[One plan: Rig]
  Rig --> D3[3D view]
  Rig --> Flat[Drawing]
  Rig --> Steps[Steps and parts]
```

The three views come from the same plan, so they cannot contradict each other.

## Rules for changes

- **No personal values in `lib/`.** Nothing may assume one certain panel, battery or place.
- **Read only.** The app must never write settings to a device.
- **A plan must look like a plan,** never like something that is connected.
- **Old values are missing values.** After 45 seconds a reading is no longer shown.
- **A new safety rule needs a test** and a line in [compatibility.md](compatibility.md) with its source, or marked as own.
- The app must keep working without internet.

## What the tests check

Every wiring plan for several systems is generated and checked: all parts connected, no wire before its part, no path from + to −, drawing on the page. The pages are tested on a 360 px wide phone at normal and large text.

Page pictures with demo data: `flutter test --update-goldens tool/shots_test.dart tool/shots_connect_test.dart`

## Bluetooth

- **Victron:** encrypted Instant readout broadcasts (AES-128-CTR). The user copies the key from VictronConnect. No connection is made.
- **ECO-WORTHY:** service `fff0`, two frames with Modbus CRC. **JBD:** service `ff00`, request and answer. These batteries accept one connection at a time.

## Not done yet

Settings and firmware (on purpose), the charger's own 30-day memory, start after a phone restart, home screen widget, 36 and 48 V.
