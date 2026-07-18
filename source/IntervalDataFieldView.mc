using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.Attention;
using Toybox.Application;
using Toybox.UserProfile;

// Full-screen data field:
//   - big interval countdown at the top (RENNEN / WANDELEN)
//   - grid with pace, HR, cadence, distance and elapsed time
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
    hidden var mAvgSpeed = null;    // m/s
    hidden var mCadence = null;     // rpm
    hidden var mHeartRate = null;   // bpm

    // HR zone boundaries in bpm: [minZ1, maxZ1, maxZ2, maxZ3, maxZ4, maxZ5]
    hidden var mHrZones = null;

    function initialize() {
        DataField.initialize();
        loadSettings();
        loadHrZones();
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

    // Called once per second while the activity records.
    function compute(info) {
        var t = (info.timerTime != null) ? info.timerTime : 0;   // ms
        mTimerSec = t / 1000;
        mDistance = (info.elapsedDistance != null) ? info.elapsedDistance : 0.0;
        mAvgSpeed = info.averageSpeed;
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
        var phaseColor = mPhaseIsRun ? Graphics.COLOR_GREEN : Graphics.COLOR_ORANGE;

        // Compact fallback if the field is placed in a small slot.
        if (h < 120) {
            dc.setColor(phaseColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h / 2, Graphics.FONT_NUMBER_MEDIUM, fmtMMSS(mRemaining),
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        // Heart rate: colored zone arc along the top edge + value.
        if (mHeartRate != null) {
            dc.setPenWidth(12);
            dc.setColor(zoneColor(hrZone(mHeartRate)), Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, cx, cx - 8, Graphics.ARC_COUNTER_CLOCKWISE, 50, 130);
            dc.drawText(cx, 22, Graphics.FONT_NUMBER_MILD, mHeartRate.format("%d"),
                Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            dc.setColor(dim, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, 22, Graphics.FONT_NUMBER_MILD, "--", Graphics.TEXT_JUSTIFY_CENTER);
        }

        // Interval countdown (the hero) + phase label, in the phase color.
        dc.setColor(phaseColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 66, Graphics.FONT_XTINY, mPhaseIsRun ? "RENNEN" : "WANDELEN",
            Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(cx, 80, Graphics.FONT_NUMBER_MEDIUM, fmtMMSS(mRemaining),
            Graphics.TEXT_JUSTIFY_CENTER);

        // Bottom 2x2 grid (HR moved to the top).
        var leftX = (w * 32) / 100;
        var rightX = (w * 68) / 100;

        drawMetric(dc, leftX,  138, "PACE",   fmtPace(mAvgSpeed), fg, dim);
        drawMetric(dc, rightX, 138, "KADANS", numOrDash(mCadence), fg, dim);
        drawMetric(dc, leftX,  178, "KM",     (mDistance / 1000.0).format("%.2f"), fg, dim);
        drawMetric(dc, rightX, 178, "TIJD",   fmtTime(mTimerSec), fg, dim);
    }

    hidden function drawMetric(dc, x, y, label, value, fg, dim) {
        dc.setColor(dim, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, Graphics.FONT_XTINY, label, Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y + 15, Graphics.FONT_SMALL, value, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // --- formatting helpers ---

    hidden function numOrDash(v) {
        return (v == null) ? "--" : v.format("%d");
    }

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
