using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.Attention;
using Toybox.Application;
using Toybox.UserProfile;
using Toybox.Lang;

// Full-screen data field, laid out in horizontal bands (see README "Layout"):
//   - top:    heart rate + zone-colored arc
//   - upper:  GEM PACE (avg) | PACE NU (current)
//   - center: TIJD | interval countdown (RENNEN/WANDELEN) | KM
//   - bottom: cadence + quality-colored arc
// The interval is managed by this field itself (no Garmin workout needed):
// we derive the current phase from timerTime and the configured run/walk seconds.
class IntervalDataFieldView extends WatchUi.DataField {

    // --- interval config (from phone settings) ---
    hidden var mRunSecs = 180;
    hidden var mWalkSecs = 60;

    // --- interval state ---
    hidden var mPhaseIsRun = true;
    hidden var mRemaining = 0;      // seconds until the next phase switch
    hidden var mStarted = false;    // suppress a buzz on the very first compute

    // --- last known metrics ---
    hidden var mTimerSec = 0;
    hidden var mDistance = 0.0;     // meters
    hidden var mAvgSpeed = null;    // m/s (whole run)
    hidden var mCurSpeed = null;    // m/s (right now)
    hidden var mCadence = null;     // rpm
    hidden var mHeartRate = null;   // bpm

    // HR zone boundaries in bpm: [minZ1, maxZ1, maxZ2, maxZ3, maxZ4, maxZ5]
    hidden var mHrZones as Lang.Array<Lang.Number> or Null = null;

    // Custom small pixel font for the metric labels.
    hidden var mLabelFont = null;

    function initialize() {
        DataField.initialize();
        loadSettings();
        loadHrZones();
    }

    // Load the custom label font once (data-field memory is tight).
    function onLayout(dc) {
        mLabelFont = WatchUi.loadResource(Rez.Fonts.LabelFont);
    }

    // Re-read run/walk seconds; called from the app on settings change.
    function loadSettings() {
        mRunSecs = getNumProp("runSeconds", 180);
        mWalkSecs = getNumProp("walkSeconds", 60);
        if (mRunSecs < 1) { mRunSecs = 1; }
        if (mWalkSecs < 0) { mWalkSecs = 0; }
    }

    hidden function getNumProp(key, def) {
        var v = Application.Properties.getValue(key);
        return (v == null) ? def : v;
    }

    // Read the user's running HR zones (set in Garmin Connect). Once is enough.
    hidden function loadHrZones() {
        try {
            if (UserProfile has :getHeartRateZones) {
                mHrZones = UserProfile.getHeartRateZones(UserProfile.HR_ZONE_SPORT_RUNNING);
            }
        } catch (e) {
            mHrZones = null;
        }
    }

    // Current HR zone 1..5, or 0 if zones/HR unknown.
    hidden function hrZone(hr) {
        if (hr == null || mHrZones == null || mHrZones.size() < 6) { return 0; }
        var z = 1;
        if (hr > mHrZones[1]) { z = 2; }
        if (hr > mHrZones[2]) { z = 3; }
        if (hr > mHrZones[3]) { z = 4; }
        if (hr > mHrZones[4]) { z = 5; }
        return z;
    }

    // Garmin's standard zone colors (gray/blue/green/orange/red).
    hidden function zoneColor(z) {
        if (z == 2) { return Graphics.COLOR_BLUE; }
        if (z == 3) { return Graphics.COLOR_GREEN; }
        if (z == 4) { return Graphics.COLOR_ORANGE; }
        if (z == 5) { return Graphics.COLOR_RED; }
        return Graphics.COLOR_LT_GRAY; // zone 1 or unknown
    }

    // Cadence quality vs the runner's physio target (>= 163 spm is good).
    hidden function cadenceColor(spm) {
        if (spm < 160) { return Graphics.COLOR_RED; }     // too low
        if (spm < 163) { return Graphics.COLOR_ORANGE; }  // borderline
        return Graphics.COLOR_GREEN;                       // good
    }

    // Called once per second while the activity records.
    function compute(info) {
        var t = (info.timerTime != null) ? info.timerTime : 0;   // ms
        mTimerSec = t / 1000;
        mDistance = (info.elapsedDistance != null) ? info.elapsedDistance : 0.0;
        mAvgSpeed = info.averageSpeed;
        mCurSpeed = info.currentSpeed;
        mCadence = info.currentCadence;
        mHeartRate = info.currentHeartRate;

        updateInterval(mTimerSec);
    }

    hidden function updateInterval(tSec) {
        var cycle = mRunSecs + mWalkSecs;
        if (cycle <= 0) { cycle = 1; }

        var pos = tSec % cycle;
        var isRun;
        var remaining;
        if (pos < mRunSecs) {
            isRun = true;
            remaining = mRunSecs - pos;
        } else {
            isRun = false;
            remaining = cycle - pos;
        }

        // Buzz whenever the phase flips (robust to skipped seconds).
        if (mStarted && isRun != mPhaseIsRun) {
            buzz(isRun);
        }
        mPhaseIsRun = isRun;
        mRemaining = remaining;
        mStarted = true;
    }

    // Strong, distinctive vibration so you don't miss the switch.
    // Entering RUN  = three sharp pulses. Entering WALK = two long pulses.
    hidden function buzz(toRun) {
        if (!(Attention has :vibrate)) { return; }
        var pattern;
        if (toRun) {
            pattern = [
                new Attention.VibeProfile(100, 300),
                new Attention.VibeProfile(0, 150),
                new Attention.VibeProfile(100, 300),
                new Attention.VibeProfile(0, 150),
                new Attention.VibeProfile(100, 300)
            ];
        } else {
            pattern = [
                new Attention.VibeProfile(100, 700),
                new Attention.VibeProfile(0, 250),
                new Attention.VibeProfile(100, 700)
            ];
        }
        Attention.vibrate(pattern);
    }

    function onUpdate(dc) {
        var bg = getBackgroundColor();
        var fg = (bg == Graphics.COLOR_BLACK) ? Graphics.COLOR_WHITE : Graphics.COLOR_BLACK;
        var dim = (bg == Graphics.COLOR_BLACK) ? Graphics.COLOR_LT_GRAY : Graphics.COLOR_DK_GRAY;

        dc.setColor(bg, bg);
        dc.clear();

        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var phaseColor = mPhaseIsRun ? Graphics.COLOR_DK_RED : Graphics.COLOR_DK_GREEN;

        // Compact fallback if the field is placed in a small slot.
        if (h < 120) {
            dc.setColor(phaseColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h / 2, Graphics.FONT_NUMBER_MEDIUM, fmtMMSS(mRemaining),
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        // --- Heart rate: value + colored zone arc across the TOP edge ---
        if (mHeartRate != null) {
            var z = hrZone(mHeartRate);
            var hrColor = (z >= 2) ? zoneColor(z) : dim;   // zone 1 = neutral (theme-safe)
            dc.setPenWidth(12);
            dc.setColor(hrColor, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, cx, cx - 8, Graphics.ARC_COUNTER_CLOCKWISE, 55, 125);
            dc.drawText(cx, 18, Graphics.FONT_NUMBER_MILD, mHeartRate.format("%d"),
                Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            dc.setColor(dim, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, 18, Graphics.FONT_NUMBER_MILD, "--", Graphics.TEXT_JUSTIFY_CENTER);
        }

        // --- Upper row: pace over the whole run vs right now ---
        drawMetric(dc, (w * 27) / 100, 48, "GEM PACE", fmtPace(mAvgSpeed), fg, dim, Graphics.FONT_TINY);
        drawMetric(dc, (w * 73) / 100, 48, "PACE NU",  fmtPace(mCurSpeed), fg, dim, Graphics.FONT_TINY);

        // --- Center hero: TIJD | interval countdown | KM (lowered, extra gap under the label) ---
        // Flanking metrics: labels aligned with the phase label, values nudged down toward the
        // big countdown's vertical centre.
        var sideL = (w * 17) / 100;
        var sideR = (w * 83) / 100;
        dc.setColor(dim, Graphics.COLOR_TRANSPARENT);
        dc.drawText(sideL, 112, mLabelFont, "TIJD", Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(sideR, 112, mLabelFont, "KM", Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(sideL, 126, Graphics.FONT_TINY, fmtTime(mTimerSec), Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(sideR, 126, Graphics.FONT_TINY, (mDistance / 1000.0).format("%.2f"),
            Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(phaseColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 102, Graphics.FONT_XTINY, mPhaseIsRun ? "RENNEN" : "WANDELEN",
            Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(cx, 124, Graphics.FONT_NUMBER_MEDIUM, fmtMMSS(mRemaining),
            Graphics.TEXT_JUSTIFY_CENTER);

        // --- Cadence: value + colored quality arc across the BOTTOM edge ---
        if (mCadence != null) {
            var cadColor = (mCadence < 130) ? dim : cadenceColor(mCadence);   // < 130 = walking
            dc.setPenWidth(12);
            dc.setColor(cadColor, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, cx, cx - 8, Graphics.ARC_COUNTER_CLOCKWISE, 235, 305);
            dc.drawText(cx, 190, Graphics.FONT_NUMBER_MILD, mCadence.format("%d"),
                Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            dc.setColor(dim, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, 190, Graphics.FONT_NUMBER_MILD, "--", Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    // Label (custom small font) on top, value below it with a small gap.
    hidden function drawMetric(dc, x, y, label, value, fg, dim, valueFont) {
        dc.setColor(dim, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, mLabelFont, label, Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y + dc.getFontHeight(mLabelFont) + 4, valueFont, value,
            Graphics.TEXT_JUSTIFY_CENTER);
    }

    // --- formatting helpers ---

    hidden function fmtMMSS(totalSec) {
        if (totalSec < 0) { totalSec = 0; }
        var m = totalSec / 60;
        var s = totalSec % 60;
        return m.format("%d") + ":" + s.format("%02d");
    }

    hidden function fmtTime(totalSec) {
        var hrs = totalSec / 3600;
        if (hrs > 0) {
            var m = (totalSec % 3600) / 60;
            var s = totalSec % 60;
            return hrs.format("%d") + ":" + m.format("%02d") + ":" + s.format("%02d");
        }
        return fmtMMSS(totalSec);
    }

    hidden function fmtPace(speed) {
        if (speed == null || speed <= 0.0) { return "--:--"; }
        var secPerKm = (1000.0 / speed).toNumber();
        return fmtMMSS(secPerKm);
    }
}
