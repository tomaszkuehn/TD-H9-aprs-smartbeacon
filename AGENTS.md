# AGENTS.md: how to work in this repository

Instructions for AI coding agents and human contributors. Read this file
before any change. It covers what this repository is, what may never be
published here, how to change the code and the docs, and how findings from
the radio get recorded.

## 1. What this repository is

The public write-up of the TD-H9 APRS project plus the **portable core** of
the smart beaconing logic:

- `README.md` is the overview and the milestone table.
- `docs/architecture.md` covers the hardware/software split, the inter-chip link, the design decisions and the rejected alternatives.
- `docs/method.md` covers the principles, the pre-flash gates, debugging examples and the failed attempts.
- `docs/results.md` is the feature status table, the scheduler parameters and the radio timing.
- `src/smartbeacon.[ch]` is the beacon scheduler (C99, no hardware, no floats).
- `src/nmea_rmc.[ch]` is the byte-at-a-time RMC parser (no buffers, no floats).
- `test/test_main.c` holds the host tests (`make test`).

The firmware work itself (SoC patcher, module firmware, reverse-engineering
tools) lives in a **separate private repository**. This repository receives
only the conclusions that have been confirmed there, written so that nobody
can rebuild or flash a firmware image from them.

## 2. Hard rules: never publish

A change that breaks any of these must not be committed:

1. **No vendor firmware or parts of it.** Never add `.fw`, `.bin` or `.hex` files, or byte dumps, disassembly listings or decompiled vendor functions. `.gitignore` blocks the file types; you must still check text content yourself.
2. **No patch locations.** Never add firmware offsets, RAM or flash addresses, register addresses of the SoC firmware, instruction encodings of patches or cave layouts. Describe behaviour instead. Write "the SoC beacon timer runs only on the main screen", not the address of the function.
3. **No container secrets.** Do not add the update-container encryption, keys, header layout or checksum procedure. "Decoded, integrity checks recomputed" is the level of detail allowed.
4. **No flashable artefacts or tooling** that would produce them: patchers, container codecs, emulators and disassemblers for the vendor core stay private.
5. **No GPL code in `src/`.** The module's RX demodulator is derived from LibAPRS/BeRTOS (GPL). The code here is MIT, so do not copy or translate any of it. Write it fresh, from a description.
6. **No personal data** beyond what the author has already published: name, callsign SP3FHI and the LinkedIn link in `README.md`. No e-mail addresses, locations of the author or other people's callsigns from logs.
7. **No unverified claims as results.** See section 5.
8. **Keep the attributions.** The SmartBeaconing credit (README *Credits*,
   `src/smartbeacon.[ch]` headers) and the *Disclaimer* section stay in place;
   any new idea taken from someone else's work gets a credit in the same way.

Before every commit run:

```sh
make check        # tests + publication guard
```

The guard (`check-publish` in the `Makefile`) fails on three things:

- tracked firmware-type files;
- hex numbers with 5 or more digits, the typical shape of a firmware address or offset;
- e-mail addresses.

It is a safety net, not a proof. Also read your own diff with rule 2 in mind.

## 3. Code: the portable core

### Build and test

```sh
make test     # cc -std=c99 -O2 -Wall -Wextra -Werror
make clean
```

Any C99 compiler works: gcc, clang, or MinGW in MSYS2/Git Bash. A warning is
an error, so code must compile cleanly with `-Wall -Wextra -Werror` on both
gcc and clang.

### Constraints, because the same code runs on a small Cortex-M0+

- Integer arithmetic only; no `float` or `double`, no `libm`.
- No heap, no stdio in `src/`. stdio is allowed only in `test/`.
- Fixed-width types from `<stdint.h>`.
- Units are part of the names: `kmh10` is 0.1 km/h, `_s` is seconds, `_ms` is milliseconds, `course` is degrees 0..359.
- Time comes from the caller (`now_ms`); there are no hidden clocks. Use unsigned subtraction (`now - then`) so wrap-around stays safe.
- `sb_tick()` is called about once per second. `sb_on_rmc()` is called for every parsed RMC.

### Relationship to the firmware

`src/smartbeacon.c` mirrors the scheduler that runs in the module firmware.
The rules and the defaults in `SB_DEFAULTS` are the field-tested values:

| Field | Value | Meaning |
|---|---|---|
| `boot_s` | 30 | no beacon during the first 30 s |
| `guard_s` | 15 | minimum gap between any two TX |
| `park_s` | 600 | interval when parked or without fix |
| `fast_s` | 60 | shortest interval |
| `park_kmh10` | 20 | below 2 km/h = parked (GNSS noise) |
| `dist_k` | 10800 | interval = dist_k / speed, about 300 m |
| `turn_min` | 30 | corner: base angle |
| `turn_slope` | 2400 | corner: + slope / speed |
| `turn_time_s` | 15 | corner: minimum gap |
| `stop_s` | 30 | one final beacon after 30 s stopped |
| `fix_tmo_s` | 5 | fix lost after 5 s without a valid RMC |

One difference is known and intentional. In the firmware, the time of the
last TX is later overwritten with the moment the radio really transmitted,
because the SoC may delay the beacon. The portable core assumes the
transmission happens when `sb_tick()` returns 1.

A change to a rule or a default here is only a **proposal** until the same
change has run in the module firmware and been field-tested. Then:

1. Change `SB_DEFAULTS` or the rule in `src/smartbeacon.c`.
2. Update the rule comment at the top of `smartbeacon.c` and the header.
3. Update or add tests in `test/test_main.c`. Every rule has at least one test that counts beacons in a simulated run (`run()`).
4. Update the parameter table in `docs/results.md` and the table above.

### Adding a test

Use the `run(&s, &t, seconds, fix, kmh10, course)` helper. It simulates
1 Hz input and returns the number of beacons. Reset with `sb_init` and
`t = 0` for each scenario. Test the boundary: one case just below the
threshold that must not fire, and one just at it that must.

## 4. Docs: how findings get here

The private project keeps a dated field log: one entry per build, with the
build hash, what was tested and the tester's own words. A finding moves to
this repository only when that log says it was tested on the radio.

When the owner reports new results:

1. Update the row in `docs/results.md`. Keep the columns *Test / Observation / Status*. Write the observation as what was seen ("APRS channel silent, other band audible"), not as an interpretation.
2. Update the milestone table in `README.md`, one line per feature.
3. If the root cause of a problem was found, add a row to *Debugging examples* in `docs/method.md` (Symptom / Root cause / Fix). If an approach failed, add a row to *Failed attempts* (Attempt / Observed / Lesson).
4. If the design changed (a new event between module and SoC, a new menu option, a new mechanism), describe it in `docs/architecture.md` at behaviour level only (rule 2).
5. Update "Status as of" in `docs/results.md`.

### Status words

Use exactly these:

| Status | Use when |
|---|---|
| `verified` | field-tested on the radio, the result matches the acceptance criteria |
| `verified (<limit>)` / `partly verified` | tested, but not every mode or case; name what is missing |
| `built, awaiting field test` | built and passed the offline gates, not on air yet |
| `failed` | moves to the failed-attempts table, out of the feature list |

Never upgrade a status on your own reasoning, on an emulator run or on a
successful build. Only the owner's field report counts.

### Style

- English, short sentences, tables for anything with more than two items.
- Markdown, LF line endings (`.gitattributes` enforces `eol=lf`), UTF-8.
- Box-drawing diagrams are fine. Keep them under about 90 columns.
- Licence: docs are CC BY 4.0 with attribution to the author (`LICENSE-DOCS.md`), and code is MIT (`LICENSE`). New files follow the folder they live in.

## 5. Working method (same as the private project)

These rules produced a project without a single bricked radio. Keep them
when proposing changes or writing about them:

- **One hypothesis per iteration.** Each build tests one idea and has written acceptance criteria and a "next hypothesis if it fails".
- **The field test decides.** Analysis, emulation and agent reasoning only propose.
- **Failed attempts are recorded** with the reason, so they are not retried. Check `docs/method.md` before suggesting an approach. Several obvious ideas are already listed there as failed: module-driven PTT, mic mute in the RF chip, interrupt UART in the module, and others.
- **Settings before firmware.** When a symptom is reported, first rule out the radio settings: GNSS mode and fix, channel modulation FM/NFM, squelch, CTCSS, menu options. Several "bugs" were settings.
- **Pre-flash gates** for every firmware build: original bytes checked, container round-trip, emulator run compared with stock, hashes recorded, previous image kept.
- **The AI proposes, the owner decides.** Do not present an agent conclusion as a fact. Say what would confirm or refute it.

## 6. Git

- Small commits, one topic each, conventional prefixes: `docs:`, `feat:`, `fix:`, `test:`, `chore:`.
- Run `make check` before committing.
- **Do not push** and do not create tags or releases without the owner's explicit approval. This repository is public, and anything pushed is effectively published for good.
- `CITATION.cff` and `.zenodo.json` describe the release. Change the version only when the owner cuts a release.

## 7. Checklists

**Field result arrived:**
results.md row → README milestone → method.md (cause/failure, if any) →
architecture.md (if the design changed) → "Status as of" date → `make check` → commit `docs: ...`.

**Scheduler rule or parameter change** (already field-tested in firmware):
`src/smartbeacon.c` + header comment → tests → `make test` →
results.md parameter table + AGENTS.md table → `make check` → commit `feat: ...`.

**Parser change:**
`src/nmea_rmc.c` → tests with real sentences (GN/GP talkers, empty fields, integer-only fields, a non-RMC sentence that must be ignored) → `make check`.
