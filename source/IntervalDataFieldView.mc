using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.Attention;
using Toybox.Application;
using Toybox.UserProfile;
using Toybox.Lang;
using Toybox.Math;

// Full-screen data field, laid out in five horizontal bands (see CLAUDE.md "What it shows"):
//   1 HARTSLAG  — HR value + segmented zone gauge
//   2 GEM. PACE (avg) | HUIDIGE PACE (current)
//   3 RENNEN / LOPEN + interval countdown (hero, phase-colored)
//   4 AFSTAND | TIJD
//   5 KADANS   — cadence value + segmented target gauge + "DOEL 163-170"
// Each metric has a colored icon + a label in the custom pixel font.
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

    // Metric icon ids (drawn at runtime with dc primitives; see drawIcon).
    enum {
        IC_HR,
        IC_AVGPACE,
        IC_CURPACE,
        IC_SWITCH,
        IC_DIST,
        IC_TIME,
        IC_CAD
    }
    hidden const ICON_W = 20;   // icons are drawn in a 20x20 box

    function initialize() {
        DataField.initialize();
        loadSettings();
        loadHrZones();
    }

    // Load the custom label font once (data-field memory is tight).
    // Icons are drawn at runtime (no bitmap resources), see drawIcon.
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

    // Five horizontal bands, matching the target native-style layout:
    //   1 HARTSLAG  (icon + value + zone gauge)
    //   2 GEM. PACE | HUIDIGE PACE
    //   3 RENNEN / LOPEN + interval countdown (hero, phase-colored)
    //   4 AFSTAND | TIJD
    //   5 KADANS    (icon + value + target gauge + "DOEL 163-170")
    function onUpdate(dc) {
        var bg = getBackgroundColor();
        var fg = (bg == Graphics.COLOR_BLACK) ? Graphics.COLOR_WHITE : Graphics.COLOR_BLACK;
        var dim = (bg == Graphics.COLOR_BLACK) ? Graphics.COLOR_LT_GRAY : Graphics.COLOR_DK_GRAY;

        dc.setColor(bg, bg);
        dc.clear();

        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;
        var r = cx;
        // Phase color: dark on a white theme (good contrast), bright on a black
        // theme (the dark variants were hard to read on black).
        var runColor = (bg == Graphics.COLOR_BLACK) ? Graphics.COLOR_RED : Graphics.COLOR_DK_RED;
        var walkColor = (bg == Graphics.COLOR_BLACK) ? Graphics.COLOR_GREEN : Graphics.COLOR_DK_GREEN;
        var phaseColor = mPhaseIsRun ? runColor : walkColor;

        // Compact fallback if the field is placed in a small slot.
        if (h < 120) {
            dc.setColor(phaseColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h / 2, Graphics.FONT_NUMBER_MEDIUM, fmtMMSS(mRemaining),
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        var valF = Graphics.FONT_TINY;
        var colL = (w * 28) / 100;
        var colR = (w * 72) / 100;

        // --- 1) HARTSLAG ---
        drawLabel(dc, cx, 6, "HARTSLAG", dim);
        if (mHeartRate != null) {
            drawIconValue(dc, cx, 15, IC_HR, mHeartRate.format("%d"), valF, fg, null, dim);
        } else {
            drawIconValue(dc, cx, 15, IC_HR, "--", valF, dim, null, dim);
        }
        drawHrGauge(dc, cx, 42, dim, fg);
        drawSep(dc, cx, cy, r, 49, dim);

        // --- 2) GEM. PACE | HUIDIGE PACE ---
        drawLabel(dc, colL, 52, "GEM. PACE", dim);
        drawLabel(dc, colR, 52, "HUIDIGE PACE", dim);
        drawIconValue(dc, colL, 61, IC_AVGPACE, fmtPace(mAvgSpeed), valF, fg, null, dim);
        drawIconValue(dc, colR, 61, IC_CURPACE, fmtPace(mCurSpeed), valF, fg, null, dim);
        drawSep(dc, cx, cy, r, 85, dim);

        // --- 3) RENNEN / LOPEN + interval countdown (hero) ---
        drawLabel(dc, cx, 90, mPhaseIsRun ? "RENNEN" : "LOPEN", phaseColor);
        drawIconValue(dc, cx, 99, -1, fmtMMSS(mRemaining),
            Graphics.FONT_NUMBER_MILD, phaseColor, null, dim);
        drawSep(dc, cx, cy, r, 133, dim);

        // --- 4) AFSTAND | TIJD ---
        drawLabel(dc, colL, 137, "AFSTAND", dim);
        drawLabel(dc, colR, 137, "TIJD", dim);
        drawIconValue(dc, colL, 146, IC_DIST, (mDistance / 1000.0).format("%.2f"), valF, fg, null, dim);
        drawIconValue(dc, colR, 146, IC_TIME, fmtTime(mTimerSec), valF, fg, null, dim);
        drawSep(dc, cx, cy, r, 170, dim);

        // --- 5) KADANS ---
        drawLabel(dc, cx, 173, "KADANS", dim);
        if (mCadence != null) {
            var cadColor = (mCadence < 130) ? dim : cadenceColor(mCadence);   // < 130 = walking
            drawIconValue(dc, cx, 181, -1, mCadence.format("%d"), valF, cadColor, null, dim);
        } else {
            drawIconValue(dc, cx, 181, -1, "--", valF, dim, null, dim);
        }
        drawCadGauge(dc, cx, 208, dim, fg);
        drawLabel(dc, cx, 214, "DOEL 163-170", dim);
    }

    // A short metric label in the custom pixel font, horizontally centered on x.
    hidden function drawLabel(dc, x, y, text, color) {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, mLabelFont, text, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // Draw [icon] value [unit] as one group, centered on cx, with text top at topY.
    // icon (an IC_* id, or -1 for none) is vertically centered against the value font;
    // unit sits on the value's baseline.
    hidden function drawIconValue(dc, cx, topY, iconId, text, font, color, unit, dim) {
        var gap = 3;
        var iw = (iconId >= 0) ? ICON_W : 0;
        var tw = dc.getTextWidthInPixels(text, font);
        var uw = (unit != null) ? dc.getTextWidthInPixels(unit, Graphics.FONT_XTINY) : 0;
        var total = tw;
        if (iw > 0) { total += iw + gap; }
        if (uw > 0) { total += gap + uw; }

        var x = cx - total / 2;
        var fh = dc.getFontHeight(font);
        if (iconId >= 0) {
            drawIcon(dc, iconId, x, topY + (fh - ICON_W) / 2);
            x += iw + gap;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, topY, font, text, Graphics.TEXT_JUSTIFY_LEFT);
        x += tw;
        if (unit != null) {
            var uh = dc.getFontHeight(Graphics.FONT_XTINY);
            dc.setColor(dim, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + gap, topY + fh - uh - 2, Graphics.FONT_XTINY, unit,
                Graphics.TEXT_JUSTIFY_LEFT);
        }
    }

    // --- runtime-drawn metric icons (20x20 box, origin at top-left x,y) ---
    // Same saturated red/blue/green palette as the bitmap variant so they read on
    // either theme. Drawn with dc primitives instead of bitmap resources.
    hidden function drawIcon(dc, id, x, y) {
        var red = 0xE03030;
        var blue = 0x3096F0;
        var green = 0x38C460;
        if (id == IC_HR) {
            dc.setColor(red, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x + 6, y + 7, 4);
            dc.fillCircle(x + 13, y + 7, 4);
            dc.fillPolygon([[x + 2, y + 8], [x + 18, y + 8], [x + 10, y + 18]]);
        } else if (id == IC_AVGPACE) {          // stopwatch
            dc.setColor(blue, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            dc.drawCircle(x + 10, y + 12, 6);
            dc.fillRectangle(x + 8, y + 1, 5, 3);   // button
            dc.fillRectangle(x + 9, y + 3, 3, 2);   // stem
            dc.setPenWidth(1);
            dc.drawLine(x + 10, y + 12, x + 14, y + 8);
            dc.fillCircle(x + 10, y + 12, 1);
        } else if (id == IC_CURPACE) {           // runner
            dc.setColor(blue, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x + 14, y + 4, 2);
            dc.setPenWidth(2);
            dc.drawLine(x + 13, y + 6, x + 8, y + 12);    // torso
            dc.drawLine(x + 12, y + 7, x + 17, y + 11);   // front arm
            dc.drawLine(x + 12, y + 7, x + 8, y + 6);     // back arm
            dc.drawLine(x + 9, y + 12, x + 14, y + 18);   // front leg
            dc.drawLine(x + 9, y + 12, x + 4, y + 16);    // back leg
            dc.setPenWidth(1);
        } else if (id == IC_SWITCH) {            // circular refresh arrows (recurring cycle)
            dc.setColor(blue, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            dc.drawArc(x + 10, y + 10, 7, Graphics.ARC_COUNTER_CLOCKWISE, 20, 160);
            dc.drawArc(x + 10, y + 10, 7, Graphics.ARC_COUNTER_CLOCKWISE, 200, 340);
            dc.setPenWidth(1);
            dc.fillPolygon([[x + 17, y + 10], [x + 13, y + 6], [x + 19, y + 6]]);  // top-right, points down
            dc.fillPolygon([[x + 3, y + 10], [x + 7, y + 14], [x + 1, y + 14]]);   // bottom-left, points up
        } else if (id == IC_DIST) {              // road to the horizon
            dc.setColor(green, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            dc.drawLine(x + 4, y + 19, x + 8, y + 3);
            dc.drawLine(x + 16, y + 19, x + 12, y + 3);
            dc.setPenWidth(1);
            dc.drawLine(x + 10, y + 18, x + 10, y + 16);
            dc.drawLine(x + 10, y + 13, x + 10, y + 11);
            dc.drawLine(x + 10, y + 8, x + 10, y + 6);
        } else if (id == IC_TIME) {              // clock
            dc.setColor(green, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            dc.drawCircle(x + 10, y + 10, 7);
            dc.setPenWidth(1);
            dc.drawLine(x + 10, y + 10, x + 10, y + 5);
            dc.drawLine(x + 10, y + 10, x + 13, y + 11);
            dc.fillCircle(x + 10, y + 10, 1);
        } else if (id == IC_CAD) {               // footprint (wide ball, tapering arch, heel, toes)
            dc.setColor(green, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x + 10, y + 9, 3);       // ball of foot
            dc.fillRectangle(x + 9, y + 9, 3, 6);  // arch
            dc.fillCircle(x + 10, y + 15, 2);      // heel
            dc.fillCircle(x + 7, y + 5, 1);        // toes
            dc.fillCircle(x + 9, y + 4, 1);
            dc.fillCircle(x + 11, y + 4, 1);
            dc.fillCircle(x + 13, y + 5, 1);
        }
    }

    // Thin band separator, clipped to the round screen so it never runs off the edge.
    hidden function drawSep(dc, cx, cy, r, y, dim) {
        var dy = y - cy;
        var inside = r * r - dy * dy;
        if (inside <= 0) { return; }
        var half = Math.sqrt(inside).toNumber() - 14;
        if (half > 82) { half = 82; }
        if (half < 20) { return; }
        dc.setColor(dim, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawLine(cx - half, y, cx + half, y);
    }

    // Horizontal segmented gauge (segs = [[from,to,color],...] as fractions 0..1)
    // with a downward marker triangle at frac (or none if frac is null).
    hidden function drawSegBar(dc, cx, y, barW, segs as Lang.Array, frac, fg) {
        var left = cx - barW / 2;
        var barH = 5;
        for (var i = 0; i < segs.size(); i++) {
            var s = segs[i] as Lang.Array;
            var x0 = left + (barW * s[0]).toNumber();
            var x1 = left + (barW * s[1]).toNumber();
            dc.setColor(s[2], Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x0, y, x1 - x0, barH);
        }
        if (frac != null) {
            if (frac < 0.0) { frac = 0.0; }
            if (frac > 1.0) { frac = 1.0; }
            var mx = left + (barW * frac).toNumber();
            dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[mx - 3, y - 5], [mx + 3, y - 5], [mx, y - 1]]);
        }
    }

    // HR zone gauge: five zone-colored segments, marker at the current HR.
    hidden function drawHrGauge(dc, cx, y, dim, fg) {
        var segs = [
            [0.0, 0.2, dim],
            [0.2, 0.4, Graphics.COLOR_BLUE],
            [0.4, 0.6, Graphics.COLOR_GREEN],
            [0.6, 0.8, Graphics.COLOR_ORANGE],
            [0.8, 1.0, Graphics.COLOR_RED]
        ];
        var frac = null;
        if (mHeartRate != null && mHrZones != null && mHrZones.size() >= 6) {
            var lo = mHrZones[0];
            var hi = mHrZones[5];
            if (hi > lo) { frac = (mHeartRate - lo).toFloat() / (hi - lo); }
        }
        drawSegBar(dc, cx, y, 100, segs, frac, fg);
    }

    // Cadence target gauge over ~120..180 spm: red / orange / green (163-170) / neutral,
    // marker at the current cadence.
    hidden function drawCadGauge(dc, cx, y, dim, fg) {
        var segs = [
            [0.0, 0.667, Graphics.COLOR_RED],
            [0.667, 0.717, Graphics.COLOR_ORANGE],
            [0.717, 0.833, Graphics.COLOR_GREEN],
            [0.833, 1.0, dim]
        ];
        var frac = null;
        if (mCadence != null) { frac = (mCadence - 120).toFloat() / 60.0; }
        drawSegBar(dc, cx, y, 100, segs, frac, fg);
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
