# Interval Run — Garmin data field

A custom Connect IQ **data field** for a **Garmin Forerunner 645 Music**, made for run/walk
interval training. It counts down to the next interval switch, buzzes hard when it flips, and
shows the metrics I care about in a five-band, native-style layout with colored HR/cadence
zone gauges.

> This README is the friendly overview + "how do I change X" guide. For exhaustive build/publish
> detail and the exact Garmin API facts, see [`CLAUDE.md`](CLAUDE.md).

## Layout

Five horizontal bands with thin separators (a native-data-screen look), on the 240×240 round screen:

```
                HARTSLAG
              ♥  148                 heart rate  + zone gauge
           [==== zone gauge ====]
    GEM. PACE          HUIDIGE PACE
    ⏱ 5:18             🏃 5:07        avg pace | current pace  (with icons)
                RENNEN
                 1:23                phase label + countdown (red run / green walk)
     AFSTAND             TIJD
     🛣 6.24            🕐 32:45      distance | elapsed time  (with icons)
                KADANS
                 166                 cadence
           [=== target gauge ===]
              DOEL 163-170
```

- **HR** and **cadence** each have a **segmented gauge bar** with a position marker (HR = 5 zone
  colors; cadence = red/orange/green/neutral around the 163–170 target).
- Icons sit next to HR, both paces, afstand and tijd; the **countdown** and **cadence** stand alone.
- The **countdown** is the hero: **red while running**, **green while walking** — dark shades on a
  white theme, bright shades on a black theme (so it stays readable on black).
- Metric labels use a tiny **custom pixel font**; the numbers use Garmin's built-in fonts. Values
  have **no unit labels** (`km` / min-per-km are implied).
- All icons are **drawn at runtime** with drawing primitives — there are no icon image files.

## How it works (the short version)

- The interval is **self-managed**. Garmin data fields aren't allowed to read a native workout's
  steps, so instead we take the running timer (`timerTime`) and compute where we are in the
  `run + walk` cycle. When the phase flips, we fire a vibration. All in `updateInterval()`.
- Run/walk lengths are **settings you change on your phone** (Garmin Connect → this field's
  settings). Defaults: 180 s run / 60 s walk.
- Everything is drawn by hand in `onUpdate()` with `dc.drawText` and drawing primitives (icons via
  `drawIcon`, gauges via `drawSegBar`) — there's no layout XML. Positions are pixel coordinates on
  the 240×240 round screen.

## Project structure

| Path | What |
|------|------|
| `source/IntervalDataFieldApp.mc` | App entry point; hands the view to the system, re-reads settings. |
| `source/IntervalDataFieldView.mc` | **Everything**: metrics, interval logic, vibration, drawing. |
| `resources/settings/` | `properties.xml` (default run/walk secs) + `settings.xml` (phone UI). |
| `resources/strings/strings.xml` | App name + setting titles. |
| `resources/fonts/` | Custom label font (`labels.fnt` + `labels_0.png`) + `fonts.xml` (A–Z, 0–9, `.`, `-`). |
| `resources/drawables/` | Placeholder launcher icon only — metric icons are drawn in code. |
| `tools/genfont.py` | Regenerates the label font (pure Python, no dependencies). |
| `build.sh` / `run-sim.sh` / `export.sh` | Compile / compile+simulate / build store package. |
| `manifest.xml`, `monkey.jungle` | App id, device target, build config. |

## Build, run, install

You need the standalone **Connect IQ SDK Manager** (with the `fr645m` device + a SDK) and a
one-time **developer key**. Full setup is in [`CLAUDE.md`](CLAUDE.md); the day-to-day loop is:

```bash
./build.sh      # -> bin/IntervalRun.prg
./run-sim.sh    # build + open the simulator with the field loaded
```

Get it on the watch either by **sideloading** (`bin/IntervalRun.prg` → `GARMIN/APPS/` via Android
File Transfer — macOS won't mount the watch normally) or via the **Connect IQ Store beta channel**
(`./export.sh` → upload the `.iq` → install from the phone). Both are documented step-by-step in
`CLAUDE.md`. On the watch: *activity settings → data screens → add a Connect IQ field → Interval Run*
as a full-screen (1-field) layout.

⚠️ **Keep `developer_key.der`** (it's gitignored). Every store update must be signed with the same
key or you can't update the app.

## How do I change… (all in `source/IntervalDataFieldView.mc`)

- **Default interval times** → `loadSettings()` (and `resources/settings/properties.xml`). The real
  values come from the phone, but these are the fallbacks/defaults.
- **The vibration pattern** → `buzz()`. It builds an array of `VibeProfile(intensity 0-100, ms)`.
  RUN = 3 sharp pulses, WALK = 2 long pulses. Make it stronger/longer by editing that array.
- **Phase colors (countdown)** → `runColor` / `walkColor` in `onUpdate()`. They're theme-aware:
  `COLOR_DK_RED`/`COLOR_DK_GREEN` on a white background, bright `COLOR_RED`/`COLOR_GREEN` on black.
- **HR zone colors** → the `segs` array in `drawHrGauge()` (5 fixed zone colors). The zone
  *boundaries* come from *your* Garmin Connect settings via `loadHrZones()` — no hardcoded thresholds.
- **Cadence colors / thresholds** → `cadenceColor()` (red <160, orange 160–162, green ≥163) colors the
  number, and the `segs` array in `drawCadGauge()` colors the gauge; plus the `< 130 = walking → gray`
  check in the cadence block of `onUpdate()`. The `DOEL 163-170` hint text is drawn just below it.
- **An icon next to a metric** → each `drawIconValue(...)` call takes an icon id (`IC_HR`, `IC_AVGPACE`,
  …) or `-1` for none. To add/remove an icon, change that argument. The shapes themselves live in
  `drawIcon()` (drawn with `fillCircle` / `drawArc` / `fillPolygon`, etc.). `IC_SWITCH` and `IC_CAD`
  are defined but currently unused.
- **Which metric goes where / move things around** → `onUpdate()`. It's organized top→bottom into the
  five numbered bands. Horizontal position of the paired cells is a percentage of width (`colL`/`colR`);
  vertical is a pixel `y` per band. Nudge those numbers. Remember it's a **round** screen — keep content
  away from the top/bottom/side edges or it gets clipped (the separators auto-clip to the circle).
- **Add a new metric** → store it from `info` in `compute()` (see the `Activity.Info` fields), then
  draw it in `onUpdate()` with `drawLabel()` (the label) and `drawIconValue()` (icon + value).
- **The tiny label font** → edit glyphs in `tools/genfont.py`, then run `python3 tools/genfont.py`
  to regenerate `resources/fonts/labels.fnt` + `labels_0.png`. It's a 5×7 pixel font (A–Z, 0–9, `.`, `-`
  + space). To make labels bigger, bump the glyph grid there (and redesign glyphs), or switch specific
  labels to `Graphics.FONT_XTINY`.

## Good to know

- **A data field can't read Garmin's native intervals** (`getCurrentWorkoutStep()` throws here) — so
  our interval is timer-based. If you set up a Garmin workout too, the two are independent.
- **A data field *can* vibrate** (`Toybox.Attention`) — that's why the buzz lives in the field.
- **Gauges** (not arcs anymore): HR and cadence use `drawSegBar()` — a short horizontal bar split
  into colored segments (fractions 0–1) with a downward marker triangle at the current value.
- **Test in the simulator, but the watch differs**: the sim anti-aliases everything; the real MIP
  screen is sharper/lower-contrast. Small fonts, thin drawn icons and colors can look different outdoors.
- **Memory is tight** on this device — the label font is loaded once in `onLayout()` and cached; the
  icons are drawn each frame with primitives (no bitmap resources to load).
