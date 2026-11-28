# Architecture

## Hardware

| Block | Role |
|---|---|
| Main SoC: JieLi AC695X (pi32v2 core) | UI and menu, user config in NV storage, PTT, RF sequencing, AX.25 frame building, beacon timer, speaker amplifier enable |
| APRS module: PY32F003 (ARM Cortex-M0+) | AFSK 1200 Bd modem TX and RX (AX.25 with X.25 FCS), GNSS receiver interface, UART link to the SoC |
| RF transceiver chip (BK4819 family) | FM TX/RX; the module's AFSK enters through the same audio input as the microphone |
| GNSS receiver | NMEA over UART to the module; its power rail is switched by a module GPIO |

One early assumption was wrong: a GPIO that looked like PTT turned out to be
the **GNSS power** switch. Toggling it explained a long-standing "no fix"
symptom. This is a good example of why every hypothesis was field-tested.

The module flash has two parts: a vendor bootloader (in-application
programming, used by the vendor updater) and the application. Only the
application is replaced, so the vendor update path keeps working as a
recovery route.

## Inter-chip link

- SLIP-framed UART between SoC and module: command byte, sub-type, payload.
- SoC → module: version/status queries, PTT control, frames to transmit, config bytes.
- Module → SoC:
  - responses;
  - NMEA relay (the SoC shows GNSS status from it);
  - received APRS frames (shown in the radio's station list);
  - after this project, a small "event" command whose payload says
    *smart beacon now*, *retry*, *echo heard* or *AFSK finished*.

The module receives on this UART by **polling into a ring buffer**, and every
long blocking loop in the module calls the poll function. An interrupt-driven
receiver was tried and hung the link (see [method.md](method.md)).

## Design: who decides what

```
            ┌──────────────────── APRS module ─────────────────────┐
 NMEA ─────▶│ RMC parser ─▶ smart beacon scheduler ──┐             │
            │ AFSK RX ─▶ AX.25 ─▶ echo detector ─────┼─ events ────┼──┐
            └────────────────────────────────────────┘             │  │
                                                                      ▼
            ┌───────────────────── main SoC ───────────────────────┐
            │ beacon timer ─▶ PTT + RF ─▶ AX.25 frame ─────────────┼──▶ module AFSK TX ─▶ RF
            │ menu: Timed Beacon OFF / ON / Smart, RX Auto Popup   │
            │ retry gate (timer beacons only), beep, PTT window    │
            └──────────────────────────────────────────────────────┘
```

The module decides *when*: smart beaconing, whether an echo came back, when
the audio has really finished. The SoC still owns *how*: PTT, RF sequencing,
frame content and the user's settings. Every module event only nudges a
stock mechanism; nothing bypasses the radio's own TX path.

### Smart beaconing

The scheduling rules follow the SmartBeaconing algorithm by Tony Arnerich
(KD7TA) and Steve Bragg (KA9MVA); see Credits in the [README](../README.md).
A small handler in the SoC, on the module's trigger, advances the **stock
beacon timer** past its threshold. The transmission then follows the stock,
already proven path, with the user's Timed Beacon interval kept as a safety
net. The menu option *Timed Beacon* got a third value, *Smart*, stored in
the existing NV byte.

### Echo and retry

After each beacon the module listens for the same frame (same sender, same
info field) coming back from a digipeater with the "has-been-repeated" bit.
No echo within ~8 s → one retry request. The SoC decides whether to honour
it: only beacons that came from the timer (ON or Smart) are repeated, never
a PTT Linkage beacon. Digipeaters drop duplicates, so a retry does not load
the network when the first copy was in fact repeated.

### PTT window

The SoC keys the transmitter for a window computed from the frame length plus
a fixed margin. The longer preamble used up most of that margin, so the
margin was increased. The module now reports the end of the audio, so the
SoC releases PTT early and a fast digipeater echo is not lost under our own
carrier. Without that report (older module) the full window still applies.

### Speaker mute

Muting the RF chip's audio path also kills the module's decoder (both share
it), so APRS frames are silenced at the **speaker amplifier enable** instead,
only while the receiver sits on the APRS channel. It is selected in the
existing *RX Auto Popup* menu, extended from 2 to 4 options.

### Menu timeout

The SoC runs its beacon timer only on the main screen. A radio left in a menu
therefore stopped beaconing. The patch counts idle ticks and sends the
stock *Exit* key after 60 s without a key press.

## Rejected alternatives

Each was tried or analysed, and each failed for a documented reason:

1. **The module keys the transmitter on its own.** It bypasses the SoC RF
   sequencing, so it is unsafe and was never reliable.
2. **Cloning the SoC RF sequence inside the module command handler.** It did
   not reproduce the radio's timing.
3. **Injecting frames into SoC internal queues.** Wrong layer: the stock timer
   path ignored them.
4. **Muting the microphone in software during the frame.** The module's audio
   enters through the same input, so the frame was muted too. Not needed in
   the end (see [results.md](results.md)).
5. **Muting the RF chip audio output for APRS frames.** Same shared path: the
   module stopped decoding.

## SoC firmware patching (overview only)

- The update container format was decoded: encryption, header and payload
  integrity checks. A patcher rebuilds a flashable image and verifies it by
  decoding it back.
- Patches live in unused code space ("caves") and are applied only after
  verifying the original bytes at each site. Each patch is a short hook that
  calls a cave and re-executes the instruction it displaced.
- New menu options reuse existing NV storage. Space came from removing an
  unused UI language (now redirected to English).

Offsets, keys and patch bytes are intentionally not published.
