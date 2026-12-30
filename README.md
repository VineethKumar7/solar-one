# SolarOne

**Repair it. Expand it. Rebuild it with the parts you can find.**

**[Open the 3D workshop](https://vineethkumar7.github.io/solar-one/)** · **[Download the Android app](https://github.com/VineethKumar7/solar-one/releases/latest/download/SolarOne.apk)** · **[Build guide](docs/build-guide.md)** · **[Parts list](docs/parts.md)**

![The solar box in 3D, taken apart and put together again](docs/images/box-3d.gif)

A ready-made power station is great until one part fails. This is the other way: a small solar box built from standard parts, so you can replace the one part that broke. It comes with a 3D workshop that shows every wire, and an offline Android app that tells you whether a new panel or battery fits and how to connect it.

The box is real: one is in use, and its last part is on the way. A photo follows when it is finished. The pictures here are the 3D model and the app with demo values.

## The idea

1. **Standard parts.** Battery, charger, fuses, sockets and inverter are separate. If one fails, you replace that one.
2. **Plugs where it matters.** The panel and the inverter plug in. Swapping or adding a battery needs a spanner, fuses and a multimeter.
3. **An app that knows the limits.** Type in the label of the panel or battery you found. You get *Fits*, *With care* or *Do not connect*, the reason, and every step in 3D.
4. **No internet needed.** Checks, plans and pictures all work offline.

## Try it in your browser

![Energy flowing from the panel through the box to the inverter](docs/images/power-flow.gif)

**[vineethkumar7.github.io/solar-one](https://vineethkumar7.github.io/solar-one/)** needs no install and works on a phone too.

- **Explore:** tap a part to see what it does, or pull the box apart.
- **Power:** set sun and loads. Switch on a 1000 W kettle and see which fuse blows.
- **Build** and **Wiring:** ten steps and every wire, with its size, fuse and both ends.

The power page is a calculation, not live data.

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

## The app

![Does it fit, how to connect it, how long it lasts](docs/images/app-connect.png)

- **Connect:** type in the label of the panel or battery you found. You get *Fits*, *With care* or *Do not connect*, the reason, and every step in 3D.
- **Plan:** choose your devices and days. It shows how long the battery lasts and what to leave off.

![Live power, battery and history](docs/images/app-live.png)

- **Now, Solar, Battery, History:** live values over Bluetooth, recorded on your phone.
- **Your own system:** on first start it asks for your battery, charger, panels, fuse and inverter.
- **Read only.** It never changes a setting on your devices.

**Live values work with** Victron SmartSolar chargers (Instant readout) and ECO-WORTHY or JBD Bluetooth batteries. Checks, plans and pictures work with any brand.

### Install

1. Download [SolarOne.apk](https://github.com/VineethKumar7/solar-one/releases/latest/download/SolarOne.apk) on your phone (Android 8 or newer). Older 32-bit phones: see [all files](https://github.com/VineethKumar7/solar-one/releases/latest).
2. Open it and allow your browser to install apps.
3. No solar box yet? Tap **Try the demo**.

It is not in the Play Store, so Android warns you about an unknown source. No account and no ads.

## Start here

| I want to... | Read |
|---|---|
| build a box like this | [Build guide](docs/build-guide.md) |
| buy the same parts | [Parts list with links](docs/parts.md) |
| know which panel or battery fits | [Compatibility rules](docs/compatibility.md) |
| stay safe | [Safety](SAFETY.md) |
| build or change the app | [Development](docs/development.md) |

## Status

- One box is in use with one 405 W panel and one 100 Ah battery. One last part is still on the way.
- The app runs on a real phone with this box.
- The fans and the bigger setup with several boxes in the 3D workshop are ideas, not built.
- **Not yet tried on real hardware:** joining a second battery, a second panel, 24 V, lead batteries and PWM chargers. Those rules come from manuals and calculation, and have automatic tests.

## Privacy

Everything stays on your phone. Only the optional sun forecast uses the internet: it sends your position, rounded to about 10 km, and the panel angle to open-meteo.com.

## Licence

[GPL-3.0](LICENSE): use it, change it and share it. If you share a changed version, share its source under the same licence. There is no warranty. Parts by others keep their own licences: [third-party notices](THIRD_PARTY_NOTICES.md).

SolarOne is not connected to Victron Energy, ECO-WORTHY or any other maker named here.
