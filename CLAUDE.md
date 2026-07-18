# Garmin Interval Run — data field

Custom Connect IQ **data field** for a **Garmin Forerunner 645 Music**, used while running.
Shows a self-managed run/walk interval countdown plus live metrics, and buzzes strongly at
each interval switch. Owner runs ~6 km, interval 3 min run / 1 min walk (configurable).

## Status

- **MVP: code-complete, not yet built/tested on device.** Build + sideload happens on the
  owner's **macOS** machine (watch connects over USB there — not in this sandbox).
- Next external steps for the owner: install the Connect IQ SDK, generate a developer key,
  build, sideload, and test on the watch. See **Build & run**.

## What it shows (MVP)

Full-screen field, 240×240 round — horizontal bands (round-screen friendly):
- Top edge: **heart rate** value + thick **arc** colored by HR zone (blue/green/orange/red; zone 1
  neutral/theme-safe) via `UserProfile.getHeartRateZones`.
- Upper row: **GEM PACE** (avg) | **PACE NU** (current speed) — paired for comparison.
- Center hero: **TIJD** | **interval countdown** (dark red running / dark green walking) +
  RENNEN / WANDELEN | **KM**.
- Bottom edge: **cadence** value + **arc** colored by physio target (gray <130 = walking,
  red 130–159, orange 160–162, green ≥163). No label, mirrors HR at top.

Buzz on switch: entering RUN = 3 sharp pulses, entering WALK = 2 long pulses.

Labels use `FONT_XTINY` (smallest built-in font). To go smaller needs a custom bitmap font resource.

## Device / SDK facts (verified against Garmin docs)

- Device id (manifest `iq:product`): **`fr645m`** (the Music variant; `fr645` is separate).
- Screen: **240×240, round**, MIP, 64 colors.
- Max Connect IQ API level: **3.2**. We target `minApiLevel="3.1.0"`.
- `Toybox.Activity.Info` units: `timerTime`/`elapsedTime` in **ms**, `elapsedDistance` in **m**,
  `averageSpeed`/`currentSpeed` in **m/s**, `currentCadence` rpm, `currentHeartRate` bpm. Any field can be `null`.
- Pace (min/km) = `1000 / speed_m_s` seconds, then format mm:ss.
- **Data field restrictions that shaped the design:**
  - `Toybox.Attention.vibrate` **is** allowed in data fields → that's why the interval buzz lives here. Guard with `Attention has :vibrate`.
  - `Activity.getCurrentWorkoutStep()` **throws `OperationNotAllowedException` in a data field** → we cannot read Garmin's native workout steps; the interval is self-managed from `timerTime`.

## Architecture

- Interval is **self-managed**, not a Garmin workout. From `timerTime` (seconds) we compute
  `pos = t % (run+walk)`; `pos < run` → RUN phase, else WALK. Buzz fires when the phase flips
  (compared to previous compute, so it's robust to skipped seconds). No buzz on the first compute.
- Run/walk lengths come from **phone settings** (`runSeconds`=180, `walkSeconds`=60 defaults),
  editable in Garmin Connect. `onSettingsChanged` re-reads them.

## File map

- `manifest.xml` — app id, `type="datafield"`, product `fr645m`, minApiLevel 3.1.0.
- `monkey.jungle` — build config (just points at the manifest; SDK auto-discovers `source/`, `resources/`).
- `source/IntervalDataFieldApp.mc` — `AppBase`; hands WatchUi the view, re-reads settings.
- `source/IntervalDataFieldView.mc` — the `DataField`: `compute()`, interval logic, `buzz()`, `onUpdate()` drawing, formatting helpers.
- `resources/strings/strings.xml` — app name + setting titles.
- `resources/settings/properties.xml` + `settings.xml` — run/walk seconds + phone UI.
- `resources/drawables/` — placeholder launcher icon (40×40 PNG) + `drawables.xml`.

## Build & run (owner, on macOS + IntelliJ)

Owner uses **IntelliJ**, not VS Code. No reliable JetBrains build/run plugin exists (the
community "Monkey C" plugin, marketplace id 8253, is syntax-highlighting only). So: standalone
**SDK Manager** for the toolchain, build/run via the repo scripts from IntelliJ's terminal or a
Shell Script run configuration.

1. Install the standalone **Connect IQ SDK Manager** (`brew install --cask connectiq-sdk-manager`
   or from developer.garmin.com/connect-iq/sdk). Open it, download a SDK (click "Use as SDK"),
   and add the device **Forerunner 645 Music** (`fr645m`). Needs a Java runtime (install a JDK if
   `monkeyc` complains). SDK lives under `~/Library/Application Support/Garmin/ConnectIQ/`;
   active SDK path is in `current-sdk.cfg` (the scripts read this).
2. Generate a developer key once (gitignored — never commit):
   ```
   openssl genrsa -out developer_key.pem 4096
   openssl pkcs8 -topk8 -inform PEM -outform DER -in developer_key.pem -out developer_key.der -nocrypt
   ```
3. Build: `./build.sh` → `bin/IntervalRun.prg`. Simulate: `./run-sim.sh` (builds + opens sim).
   `run-sim.sh` `cd`s into `bin/` first because macOS `monkeydo` rejects a path in the .prg arg.
   In IntelliJ these can be Shell Script run configurations (script path = the .sh, working dir = project root).
4. Sideload to the watch: macOS doesn't mount the 645M as a normal drive (MTP). Quit **Garmin
   Express** fully, connect USB, use **Android File Transfer** to copy `bin/IntervalRun.prg` into
   `GARMIN/APPS/`. (Install any store CIQ app once first so that folder exists.)
5. On the watch: activity settings → data screens → add a Connect IQ field → pick "Interval Run"
   as a full-screen (1-field) layout.

Helper scripts: `build.sh` (compile) and `run-sim.sh` (compile + simulator). Both auto-locate the
active SDK via `current-sdk.cfg`.

## Roadmap (post-MVP, not built yet)

- Show meters/seconds ahead of / behind the **previous run** or **fastest run** (ghost pace).
  Needs storing per-run history (`Application.Storage`) — distance/time samples — and comparing.
  Open question: what to compare against and how to key runs.
- Possibly a short pre-switch warning buzz a few seconds before the phase change.

## Gotchas / notes

- The watch only leaves the desk during runs; no all-day wear.
- Sandbox = git repo/editor only. No SDK, no watch, no simulator here — don't try to build in-sandbox.
- Launcher icon is a plain placeholder; replace if desired.
