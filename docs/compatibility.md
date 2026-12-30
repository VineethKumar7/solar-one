# What fits?

The app does this for you: **Connect → Solar panel** or **Battery**. These are the rules behind it. The code is in [`compat.dart`](../app/lib/data/compat.dart); change both together.

Rules marked **own** are cautious choices of this project, not a maker's limit.

## Solar panels: volts first

| Victron charger | Never above | Label volts (Voc) up to, **own** | Short circuit amps\* | Charges with |
|---|---|---|---|---|
| 75/10 | 75 V | 65 V | 10 A | 10 A |
| 75/15 | 75 V | 65 V | 15 A | 15 A |
| 100/15 | 100 V | 87 V | 15 A | 15 A |
| 100/20 | 100 V | 87 V | 20 A | 20 A |
| 100/30 | 100 V | 87 V | 35 A | 30 A |
| 100/50 | 100 V | 87 V | 60 A | 50 A |

\* According to Victron's manual, more is only a danger when + and − are swapped. So measure first.

1. **Volts.** Add up the open circuit volts (Voc) of all panels in a row. Frost raises them, so the app adds 14 % (**own**).
2. **Enough volts.** The charger starts at 5 V above the battery. For 12 V use at least 21 V Voc, for 24 V at least 36 V (**own** margin).
3. **Watts do no harm** with these MPPT chargers. They take what they need: a 75/15 passes on about 200 W at 12 V.
4. **Side by side** (+ to +, − to −): the volts must be close. Up to 5 % is good, above 15 % is a no (**own**). Three or more need a fuse each.
5. **In a row** (+ to −): the volts add up and the weakest panel sets the current.
6. **PWM chargers** pass the panel current straight on. The short circuit amps must stay below the charger's rating.

**Example.** Two panels with 37.2 V on a 75/15: in a row that is 74.4 V on the label, but about 85 V in frost. That destroys the charger. Side by side it stays at 37.2 V.

## Batteries

| New battery | Instead of the old one | Joined to it |
|---|---|---|
| Same brand, model, size and volts | Yes | Yes, up to 4 in total, if the maker allows it |
| Other LiFePO4, same volts | Yes, check its charge limit | Never |
| Lead, AGM, gel | With care: change the charger's battery type, use half the capacity, only with fresh air | Never with LiFePO4 |
| Other volts | Never | Never |
| Li-ion, 3.6 or 3.7 V cells | Never | Never |
| Power station | Charge it from a 12 V socket | Never |

Before joining equal batteries: charge each to 100 %, let them rest, and measure. They must be within 0.1 V (**own**; 0.2 V for a 24 V system). Use equal cable lengths and a fuse at both ends of the + cable.

Charge limits when the manual gives none (**own**): LiFePO4 0.5 A per Ah, lead 0.2 A per Ah.

## Sources

- [Victron SmartSolar 75/10 to 100/20 manual](https://www.victronenergy.com/media/pg/Manual_SmartSolar_MPPT_75-10_up_to_100-20/en/technical-specifications.html)
- [Victron SmartSolar 100/30 and 100/50 manual](https://www.victronenergy.com/media/pg/Manual_SmartSolar_MPPT_100-30__100-50/en/technical-specifications.html)
- [ECO-WORTHY battery manual](https://cdn.shopify.com/s/files/1/0253/9752/6580/files/12V100AH_12V150AH_24V100AH_48V50AH.pdf): joining batteries. It covers their standard models, so check the one for yours
