# Interval Run — Garmin data field

A custom Connect IQ **data field** for a **Garmin Forerunner 645 Music**, made for run/walk
interval training. It counts down to the next interval switch, buzzes hard when it flips, and
shows the metrics I care about — with heart rate and cadence as colored arcs along the edges.

> This README is the friendly overview + "how do I change X" guide. For exhaustive build/publish
> detail and the exact Garmin API facts, see [`CLAUDE.md`](CLAUDE.md).

## Layout

```
            ( ~~~ HR zone arc ~~~ )
                    122                 heart rate (colored by HR zone)
     GEM PACE               PACE NU
      2:20                   1:49       avg pace  |  current pace
     TIJD      RENNEN          KM
     0:15       2:45          0.11      time | countdown (red run/green walk) | distance
                    92                  cadence (colored by target)
            ( ~~~ cadence arc ~~~ )
```

- **HR** and **cadence** each have a thick arc along the top / bottom edge, colored by zone/quality.
- The **countdown** is the hero in the center: dark **red while running**, dark **green while walking**.
- Metric labels use a tiny **custom pixel font**; the numbers use Garmin's built-in fonts.

## How it works (the short version)

- The interval is **self-managed**. Garmin data fields aren't allowed to read a native workout's
  steps, so instead we take the running timer (`timerTime`) and compute where we are in the
  `run + walk` cycle. When the phase flips, we fire a vibration. All in `updateInterval()`.
- Run/walk lengths are **settings you change on your phone** (Garmin Connect → this field's
  settings). Defaults: 180 s run / 60 s walk.
- Everything is drawn by hand in `onUpdate()` with `dc.drawText` / `dc.drawArc` — there's no
  layout XML. Positions are pixel coordinates on the 240×240 round screen.

## Project structure

| Path | What |
|------|------|
| `source/IntervalDataFieldApp.mc` | App entry point; hands the view to the system, re-reads settings. |
| `source/IntervalDataFieldView.mc` | **Everything**: metrics, interval logic, vibration, drawing. |
| `resources/settings/` | `properties.xml` (default run/walk secs) + `settings.xml` (phone UI). |
| `resources/strings/strings.xml` | App name + setting titles. |
| `resources/fonts/` | Custom label font (`labels.fnt` + `labels_0.png`) + `fonts.xml`. |
| `resources/drawables/` | Placeholder launcher icon. |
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
- **Phase colors (countdown)** → `phaseColor` in `onUpdate()` (`COLOR_DK_RED` running /
  `COLOR_DK_GREEN` walking).
- **HR zone colors** → `zoneColor()`. Zones themselves come from *your* Garmin Connect settings via
  `loadHrZones()` — no need to hardcode thresholds.
- **Cadence colors / thresholds** → `cadenceColor()` (red <160, orange 160–162, green ≥163) plus the
  `< 130 = walking → gray` check in the cadence block of `onUpdate()`.
- **Which metric goes where / move things around** → `onUpdate()`. It's organized top→bottom in
  labeled sections (HR / upper row / center hero / cadence). Horizontal position is a percentage of
  width (e.g. `(w * 27) / 100`); vertical is a pixel `y`. Nudge those numbers. Remember it's a
  **round** screen — keep content away from the top/bottom/side edges or it gets clipped.
- **Add a new metric** → store it from `info` in `compute()` (see the `Activity.Info` fields), then
  draw it in `onUpdate()` (use `drawMetric()` for a label+value pair).
- **The tiny label font** → edit glyphs/size in `tools/genfont.py`, then run `python3 tools/genfont.py`
  to regenerate `resources/fonts/labels.fnt` + `labels_0.png`. It's a 5×7 pixel font (A–Z + space).
  To make labels bigger, bump the glyph grid there (and redesign glyphs), or switch specific labels
  back to `Graphics.FONT_XTINY` in `drawMetric()` / the TIJD-KM draws.

## Good to know

- **A data field can't read Garmin's native intervals** (`getCurrentWorkoutStep()` throws here) — so
  our interval is timer-based. If you set up a Garmin workout too, the two are independent.
- **A data field *can* vibrate** (`Toybox.Attention`) — that's why the buzz lives in the field.
- **Arcs**: `drawArc(cx, cx, radius, dir, startDeg, endDeg)` with 0°=3 o'clock, 90°=top, 270°=bottom.
  Top HR arc = 55→125°, bottom cadence arc = 235→305°, both counter-clockwise.
- **Test in the simulator, but the watch differs**: the sim anti-aliases everything; the real MIP
  screen is sharper/lower-contrast. Small fonts and colors can look different outdoors.
- **Memory is tight** on this device — the label font is loaded once in `onLayout()` and cached.
