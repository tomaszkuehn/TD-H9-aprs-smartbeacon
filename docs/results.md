# Results

All tests used a real radio on air, with reception checked on a second
receiver, on digipeaters and on APRS-IS. A row is **verified** only after a
field test; offline checks (emulator, round-trip decode, hashes) are a gate
before flashing, never a result.

Status as of 2026-11-28.

## Feature status

| Feature | Test | Observation | Status |
|---|---|---|---|
| Patched SoC boots | flash over USB-C, power cycle, menu walk | normal operation, no regression | verified |
| Module frame in TX window | module replaces frame content every 15 s | frames decoded correctly on air | verified |
| Triggered TX | module sends "transmit now" | radio keys up through the stock path | verified |
| Smart beaconing | urban route with real GNSS | rate follows speed, corners and stops trigger beacons | verified |
| Radio alias | custom alias in config | shown in Radio Info | verified |
| Menu *Timed Beacon* OFF / ON / Smart | ON: beacon every 60 s; Smart: on the move | ON and Smart behave as designed, the choice survives power-off | verified (OFF not tested separately) |
| PTT Linkage ON / OFF | beacon after a voice PTT | ON: beacon after PTT, timer keeps running; OFF: no beacon | verified |
| APRS receive in the module | frame from another radio | decoded, station shown in the radio's list | verified |
| Longer AFSK preamble | timed beacon via digipeaters | timed beacons are now repeated (before: heard locally only) | verified |
| Longer PTT window | short beacons observed sometimes | no more truncated frames after the change | verified |
| Repeater echo + one retry | beacon without a digipeater echo | one retry, only for timer beacons, never for PTT Linkage | verified (combined build) |
| Statistics entry in the station list | counters TX / retry / echo-confirmed | entry visible, counters grow | verified |
| Auto exit from menu after 60 s | leave the radio in a menu | returns to the main screen, beacons resume | verified |
| Speaker mute for APRS frames | APRS channel with traffic, other band active | APRS channel silent, other band audible, frames still decoded | verified |
| *RX Auto Popup* OFF / ON / Mute / ON+Mute | menu with 4 options | marks drawn, choice persists; not every mode tested separately | partly verified |
| Double beep on repeater echo | beacon repeated by a digi | double beep when the echo comes back | verified |
| Early PTT release after the frame | fast digi echo right after TX | PTT drops when the module reports the end of the frame; the echo is heard | verified |

Mic muting during the frame turned out to be unnecessary: the field test
showed the microphone is effectively silent while the module drives the
modulator.

## Default scheduler parameters

See [src/smartbeacon.c](../src/smartbeacon.c). The same values run in the
module firmware.

| Situation | Beacon |
|---|---|
| parked (< 2 km/h) or no fix | every 10 min |
| walking 5 km/h | ~every 216 s (~300 m) |
| cycling 15 km/h | ~every 72 s |
| driving >= 18 km/h | every 60 s |
| corner | > 30 deg + 2400/speed, at least 15 s apart |
| stop | one beacon after 30 s parked |
| fix acquired / regained | immediately |

## Radio timing (measured / derived)

| Item | Value |
|---|---|
| AFSK preamble | 96 HDLC flags, ~640 ms (48 flags were too short for a cold TX start) |
| typical position frame (66 B with path WIDE1-1,WIDE2-2) | ~1.18 s on air |
| echo wait after own TX | 8 s + 0..1 s random |
| retries per beacon | 1 |
| echo counted for statistics | H bit seen within 30 s |
