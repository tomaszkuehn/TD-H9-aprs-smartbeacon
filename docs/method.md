# Method

## Principles

- **One iteration = one hypothesis.** Each firmware build tests exactly one
  idea, so a field result cannot be ambiguous.
- **A field test beats disassembly.** Static analysis proposes; the radio on
  the air decides. Nothing was declared working before a hardware test.
- **Failed attempts registry.** Each failed path gets an entry with the
  observed behaviour and the root cause, so it is never retried by accident
  (by a person or by the AI agent).
- **Check the radio settings before blaming the firmware.** Several "bugs"
  were channel or GNSS settings (see the table below).
- **Write down acceptance criteria before the field test**: what should
  happen, what counts as failure, what the next hypothesis is if it fails.

## Pre-flash gates (every SoC build)

1. Verify the original bytes at every patch site before writing.
2. Rebuild the update container and recompute all integrity checks.
3. Round-trip: decode the produced image and compare it with the intended binary.
4. Boot the patched app in a custom **pi32v2 instruction-set emulator** and
   compare the instruction count, final PC and unimplemented opcodes with
   the stock baseline.
5. Record a SHA-256 of the image and keep the previous image for rollback.

Module builds are pinned the same way: the released image must be
byte-identical when rebuilt with the pinned compiler version.

Result: no bricked radio across the whole project.

## Debugging examples

| Symptom | Root cause | Fix |
|---|---|---|
| No GNSS fix after a firmware change | GPIO assumed to be PTT was GNSS power | stopped toggling it |
| SoC drops GNSS data under load | NMEA relayed in chunks cut mid-sentence | flush after UART idle, like the stock module |
| Unstable fix shown by the radio | bad NMEA checksum formatting in relay | correct hex checksum, dynamic timing |
| Beacons while standing still | GNSS speed noise | parked threshold of 2 km/h |
| Beacon cadence did not follow module | three wrong "cadence source" leads | traced the real SoC beacon timer |
| Radio stuck at "Querying..." | interrupt-driven UART RX in the module | back to polling into a ring buffer, called from every wait loop |
| Timed beacons heard locally but not digipeated (PTT Linkage ones were) | cold TX start: the preamble was too short | preamble 48 → 96 flags |
| Some beacons truncated, the retry fine | the SoC PTT window margin no longer covered the longer preamble | larger window margin |
| No beacons while a menu is open | SoC beacon timer runs only on the main screen | auto exit after 60 s idle |
| Idle counter never expired | the chosen "free" RAM cell is overwritten at boot by an init table | count up from a value the code owns; check data tables before using any RAM gap |
| No APRS frames in any mode | GNSS option set to GPS without a fix: stock SoC refuses to send | not a bug; check the GNSS fix first |
| Audio on the APRS channel opened late | the channel was set to narrow FM | not a bug; channel setting |
| Station list filled with junk while testing RX | squelch fully open, noise decoded | test with normal squelch; CRC rejects the junk |

## Failed attempts (selection)

| Attempt | Observed | Lesson |
|---|---|---|
| Module keys PTT itself | unreliable, bypasses RF sequencing | keep the SoC in charge of TX |
| Post a new message type to the SoC APRS task | silently dropped: no consumer for that sub-type | find the consumer before adding a producer |
| Mic mute in the RF chip during the beacon | radio keyed, no APRS audio | AFSK shares the mic input |
| Interrupt-driven module UART RX | link hung | polling + ring buffer |
| Idle timeout reset at the main-loop tick | never fired: the tick runs in menus too | "main loop" is not "main screen" |

## Tooling

Python (patcher, container codec, table parsers, emulator, disassembler),
the vendor pi32v2 toolchain (clang/objdump) for instruction encoding checks
and cave assembly, arm-none-eabi-gcc (pinned version) for the module, Ghidra,
UART sniffers, WSL, git. Field results go into a dated log the same day,
with the build hash and the tester's own words.

## Working with AI

The AI agent sped up the repetitive parts: mapping functions in disassembly,
writing one-off scripts, checking instruction encodings, keeping notes.
It also produced confident but wrong conclusions, which is why the
failed-attempts registry and the "field test first" rule existed. The
direction, the hypotheses and the go/no-go on every flash stayed with me.
The rules an agent follows in this repository are in [AGENTS.md](../AGENTS.md).
