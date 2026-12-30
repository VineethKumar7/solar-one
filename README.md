# SolarOne

**Repair it. Expand it. Rebuild it with the parts you can find.**

A ready-made power station is great until one part fails. In a long blackout you cannot know what will break, or which panel or battery you will be able to get. SolarOne is the other way: a small solar box built from standard parts, and an offline Android app that tells you whether a new part fits and shows you how to connect it.

<!-- Photo of the finished box goes here: docs/images/box.jpg -->

| Is it safe to connect? | How do I connect it? | How long will it last? |
|---|---|---|
| ![What fits my system](docs/images/what-fits.png) | ![Joining a second battery in 3D](docs/images/join-battery-3d.png) | ![Planning days without sun](docs/images/plan.png) |

## The idea

1. **Standard parts.** Battery, charger, fuses, sockets and inverter are separate. If one fails, you replace that one.
2. **Plugs where it matters.** The panel and the inverter plug in. Swapping or adding a battery needs a spanner, fuses and a multimeter.
3. **An app that knows the limits.** Type in the label of the panel or battery you found. You get *Fits*, *With care* or *Do not connect*, the reason, and every step in 3D.
4. **No internet needed.** Checks, plans and pictures all work offline.

### Box or power station?

| | SolarOne box | Ready-made power station |
|---|---|---|
| One part fails | Replace that part | Depends on the maker. Jackery, for example, calls its stations [sealed systems](https://www.jackery.com/blogs/buying-advice/can-you-replace-a-jackery-battery) without a user-replaceable battery |
| Other solar panel | Any that stays within the charger's limits, and the app checks it | Within the limits and plug of the station |
| More battery | Up to 4 equal batteries side by side, if their maker allows it | Some models, usually with the maker's own add-on battery |
| Work and knowledge | You build it and you are responsible for it | Unpack and use |
| Safety approval and warranty | Only for the single parts, not for the box | For the whole device |
| Size and weight | Bigger and heavier | Compact |

If you want something that just works out of the box, buy a power station. If you want something you can still fix when no shop is open, build this.

## What the app does

- **Asks for your system** on first start: 12 or 24 V, LiFePO4 or lead, any charger, any panels, fuse and inverter.
- **Connect:** checks new panels and batteries, with 3D pictures, a drawing, a parts list and steps.
- **Plan:** choose your devices and days. It shows how long the battery lasts and what to leave off.
- **Now, Solar, Battery, History:** live values over Bluetooth, recorded on your phone.
- **Read only.** It never changes a setting on your devices.

| Live | Your system in 3D | Setup check |
|---|---|---|
| ![Live values, demo data](docs/images/now.png) | ![System in 3D](docs/images/system-3d.png) | ![Setup summary](docs/images/setup-summary.png) |

**Live values work with** Victron SmartSolar chargers (Instant readout) and ECO-WORTHY or JBD Bluetooth batteries. Checks, plans and pictures work with any brand.

## Start here

| I want to... | Read |
|---|---|
| build a box like this | [Build guide](docs/build-guide.md) |
| buy the same parts | [Parts list with links](docs/parts.md) |
| know which panel or battery fits | [Compatibility rules](docs/compatibility.md) |
| stay safe | [Safety](SAFETY.md) |
| build or change the app | [Development](docs/development.md) |

```bash
cd app
flutter test
flutter build apk --release --split-per-abi --target-platform android-arm64
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

## Status

- One box is built and in use with one 405 W panel and one 100 Ah battery.
- The app runs on a real phone with this box.
- **Not yet tried on real hardware:** joining a second battery, a second panel, 24 V, lead batteries and PWM chargers. Those rules come from manuals and calculation, and have automatic tests.

## Privacy

Everything stays on your phone. Only the optional sun forecast uses the internet: it sends your position, rounded to about 10 km, and the panel angle to open-meteo.com.

## Licence

Not chosen yet, so all rights are reserved for now. Parts by others: [third-party notices](THIRD_PARTY_NOTICES.md).

SolarOne is not connected to Victron Energy, ECO-WORTHY or any other maker named here.
