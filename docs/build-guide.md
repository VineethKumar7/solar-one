# Build guide: the reference box

This is how the first box is built. Use it as a pattern and adapt it to your parts. Read [Safety](../SAFETY.md) first.

![The reference box in 3D](images/box-3d.gif)

Turn it yourself: [3D workshop](https://vineethkumar7.github.io/solar-one/), with every step under **Build** and every wire under **Wiring**.

## Parts

Every part with its shop link: [parts list](parts.md).

| Part | Used here | What matters when you replace it |
|---|---|---|
| Battery | 12.8 V, 100 Ah LiFePO4 (1,280 Wh), 100 A protection, Bluetooth | Same volts. Own protection circuit (BMS) with low-temperature cut-off |
| Solar charger | Victron SmartSolar MPPT 75/15 | Highest panel volts and charge amps |
| Solar panel | 405 W, 37.2 V open circuit, 13.76 A short circuit | Volts, see [compatibility](compatibility.md) |
| Main fuse | MRBF terminal fuse holder with two fused studs, 50 A | Sits directly on battery + |
| Main switch | 300 A battery isolator | Rated above the main fuse |
| Fuse block | 6 slots for blade fuses, with negative bar | One slot for each outlet |
| Inline fuse holders | 2, for 20 A and 30 A blade fuses | Wire at least 12 AWG |
| Outlets | USB-C socket, two 12 V sockets, voltmeter | |
| Inverter | 1000 W pure sine, stands outside the box | Limited by fuse, cable and battery |
| Inverter plug | SB175 connector with 4 AWG leads | Plugs in and out without tools |
| Solar plug | Two-pole panel plug with cover, on top | Same type and size on both sides |
| Case | Hard case on wheels | Room for air around the charger |
| Tools | Ratchet crimper for 0.5 to 6 mm², wire stripper, insulated spanner, multimeter | A loose crimp gets hot |

## How it is wired

```mermaid
flowchart LR
  P[Solar panel] --> SP[Solar plug] --> C[Charger 75/15]
  C -->|20 A fuse| A
  B[Battery +] --> M[Main fuse holder]
  M --> A[Stud A, 50 A]
  M --> D[Stud B, own fuse]
  A --> S[Main switch] -->|30 A fuse| F[Fuse block]
  F --> U[USB 10 A]
  F --> K[12 V sockets 15 A]
  F --> V[Voltmeter 2 A]
  D --> I[Inverter plug]
```

All negative wires end at battery −, or at the fuse block's negative bar, which goes to battery −.

**Two choices worth copying**

- **The charger is on the battery side of the switch.** It must never see the panel without the battery, so the switch must not be able to cut the battery off.
- **The inverter has its own fused stud.** It can be unplugged and upgraded without touching the rest.

## Order

Panel unplugged, inverter unplugged, all blade fuses out, switch off.

| # | Connection | Wire | Fuse |
|---|---|---|---|
| 1 | Main fuse holder onto battery + | none, bolts on | 50 A on stud A |
| 2 | Stud A → main switch, input | 10 AWG red, 25 cm | from stud A |
| 3 | Stud B → inverter plug + | 4 AWG red | 50 A: about 550 W. 150 A: full 1000 W |
| 4 | Inverter plug − → battery − | 4 AWG black | none |
| 5 | Switch output → fuse block + | 12 AWG red | 30 A inline |
| 6 | Fuse block negative bar → battery − | 10 or 12 AWG black | none |
| 7 | USB socket | 12 AWG | 10 A |
| 8 | 12 V sockets, one slot each | 12 AWG | 15 A each |
| 9 | Voltmeter | own thin leads | 2 A |
| 10 | Charger battery − → battery − | 10 AWG black | none |
| 11 | Charger battery + → stud A | 10 AWG red | 20 A inline, near the stud |
| 12 | **Test:** fuses in, switch on. The voltmeter shows about 13 V and nothing gets warm | | |
| 13 | Set the charger: LiFePO4, 12 V fixed | | |
| 14 | Solar plug → charger PV, check + and − | 4 mm² solar cable | none for one panel |
| 15 | Panel into the solar plug, **last** | MC4 extension | |

## Repair, step by step

| Broken | What to do |
|---|---|
| Panel | Unplug it, check the new one in the app, plug it in |
| Inverter | Unplug it. 12 V and USB keep working |
| One outlet | Take out its fuse and swap the socket |
| Charger | Panel first, then the 20 A fuse. Check limits, fuse and cable for the new one |
| Battery | App → Connect → Battery shows the steps for your replacement |

## Spare parts worth keeping

Blade fuses in every size used, one main fuse, ring terminals, two inline fuse holders, a pair of MC4 Y plugs, 1 m of red and black 10 AWG wire, and the multimeter with a spare battery.
