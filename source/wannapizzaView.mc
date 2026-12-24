using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.Math;
using Toybox.Attention;
using Toybox.FitContributor;
using Toybox.System;

using Toybox.Application;
using Toybox.Lang;
using Toybox.Time;
using Toybox.Time.Gregorian;

// Foods, in the order of the "food" setting (and FOODS in art/make_food_art.py).
//   pizza:   1 slice of a 14" pizza                      288 kcal
//   beer:    500 ml of regular beer, 43 kcal/100 ml (USDA) 215 kcal
//   ramen:   1 pack (120 g) of Shin Ramyun                500 kcal
//   chicken: 1 batter-fried drumstick with skin (USDA)    193 kcal
const FOOD_KCAL = [288.0, 215.0, 500.0, 193.0];
const FOOD_NAME = ["Pizza", "Beer", "Ramen", "Chicken"];
const FOOD_ALERT = ["+1 Slice!", "+1 Beer!", "+1 Ramen!", "+1 Chicken!"];
// How a food fills up as it is earned: 0 from the tip (pizza), 1 from the bottom (beer),
// 2 from the left.
const FOOD_FILL = [0, 1, 2, 2];

function readSetting(key) {
    try {
        if (Application has :Properties) {
            return Application.Properties.getValue(key);
        }
        return Application.getApp().getProperty(key);
    } catch (e) {
        return null;
    }
}

function toNum(v) {
    if (v instanceof Lang.String) {
        v = v.toFloat();
    }
    if (v instanceof Lang.Number || v instanceof Lang.Float || v instanceof Lang.Long || v instanceof Lang.Double) {
        return v;
    }
    return null;
}

// The chosen food (0..3); pizza by default.
(:foods)
function readFood() {
    var v = toNum(readSetting("food"));
    if (v == null || v < 0 || v >= FOOD_KCAL.size()) {
        return 0;
    }
    return v.toNumber();
}

// 16 KB devices have only the pizza bitmaps.
(:pizzaonly)
function readFood() {
    return 0;
}

// kcal per serving: the custom setting if set, else the food's usual calories.
function readKcal(food) {
    var v = toNum(readSetting("kcalPerItem"));
    if (v != null && v >= 10) {
        return v.toFloat();
    }
    return FOOD_KCAL[food];
}

// Saved data (the weekly total): Application.Storage where available, else the object store.
(:weekly)
function storeGet(key) {
    if (Application has :Storage) {
        return Application.Storage.getValue(key);
    }
    return Application.getApp().getProperty(key);
}

(:weekly)
function storeSet(key, value) {
    if (Application has :Storage) {
        Application.Storage.setValue(key, value);
    } else {
        Application.getApp().setProperty(key, value);
    }
}

// Draws a food bitmap at (x, y). frac (0..1) is how much of it is earned: the earned part is
// drawn in colour, the rest as a grey ghost.
function drawFood(dc, x, y, frac, color, ghost, fill) {
    if (frac >= 1.0) {
        dc.drawBitmap(x, y, color);
        return;
    }
    if (!(dc has :setClip)) {
        // Old devices cannot clip: show it in colour once it is at least half earned.
        dc.drawBitmap(x, y, frac >= 0.5 ? color : ghost);
        return;
    }
    dc.drawBitmap(x, y, ghost);
    if (frac <= 0.0) {
        return;
    }
    var w = color.getWidth();
    var h = color.getHeight();
    if (fill == 1) {
        var ch = (h * frac).toNumber() + 1;
        dc.setClip(x, y + h - ch, w, ch);
    } else {
        // A pizza slice is roughly a triangle with its tip on the left: area grows with width squared.
        var cw = (fill == 0) ? w * Math.sqrt(frac) : w * frac;
        dc.setClip(x, y, cw.toNumber() + 1, h);
    }
    dc.drawBitmap(x, y, color);
    dc.clearClip();
}

class wannapizzaView extends WatchUi.DataField {

    hidden var mCount = 0.0;           // servings earned in this activity
    hidden var mFood = 0;
    hidden var mKcal = 288.0;          // kcal per serving

    // Weekly total, in kcal. Week = Monday to Sunday, local time.
    hidden var mWeekKey = -1;          // day number of this week's Monday
    hidden var mWeekBase = 0.0;        // finished activities of this week
    hidden var mCur = 0.0;             // the activity in progress (or the last one)
    hidden var mCurStart = null;       // its start time, to tell activities apart
    hidden var mCurDone = false;       // already added to mWeekBase
    hidden var mTick = 0;
    hidden var mLastWhole = -1;        // -1 until the first compute(), so no alert on start-up
    hidden var mRecordField;           // per-second chart in Garmin Connect
    hidden var mSessionField;          // total in the activity summary
    hidden var mFg;

    // Loaded bitmaps and which size they are (-1: none).
    hidden var mColor = null;
    hidden var mGhost = null;
    hidden var mLoaded = -1;
    hidden var mMaxIdx = 0;

    // Field geometry. mOx/mOy is where the field is drawn in the dc (always 0 on a device);
    // mFx/mFy is where it sits on the screen, inferred from the obscurity flags, so slices can
    // be kept inside a round bezel.
    hidden var mW = 0;
    hidden var mH = 0;
    hidden var mOx = 0;
    hidden var mOy = 0;
    hidden var mFx = 0;
    hidden var mFy = 0;
    hidden var mRound = false;
    hidden var mScx = 0;
    hidden var mScy = 0;
    hidden var mR2 = 0;
    // Centre and size of the visible part of the field (field coordinates).
    hidden var mCx = 0.0;
    hidden var mCy = 0.0;
    hidden var mVw = 0.0;
    hidden var mVh = 0.0;

    hidden const TEXT_FONTS = [Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL,
                               Graphics.FONT_TINY, Graphics.FONT_XTINY];

    function initialize() {
        DataField.initialize();
        // Some old devices (epix) have no FIT recording.
        if (self has :createField) {
            mRecordField = createField("Guilt-free Treats", 0, FitContributor.DATA_TYPE_FLOAT,
                {:mesgType => FitContributor.MESG_TYPE_RECORD, :units => "servings"});
            mSessionField = createField("Total Treats", 1, FitContributor.DATA_TYPE_FLOAT,
                {:mesgType => FitContributor.MESG_TYPE_SESSION, :units => "servings"});
            mRecordField.setData(0.0);
            mSessionField.setData(0.0);
        }
        mFood = readFood();
        mKcal = readKcal(mFood);
        mMaxIdx = maxSizeForMemory();
        loadWeek();
    }

    // Called by the app when the user changes settings in Garmin Connect.
    function onSettingsChanged() {
        var food = readFood();
        if (food != mFood) {
            mFood = food;
            mColor = null;
            mGhost = null;
            mLoaded = -1;
            mMaxIdx = maxSizeForMemory();
        }
        mKcal = readKcal(mFood);
        mLastWhole = -1;    // the count jumps; do not celebrate that
    }

    // ---- weekly total. Left out on 16 KB devices (monkey.jungle), where it does not fit.

    // Day number (local) of the Monday of this week.
    (:weekly)
    hidden function weekKey() {
        var today = Time.today();
        var dow = Gregorian.info(today, Time.FORMAT_SHORT).day_of_week;   // 1 = Sunday
        return (today.value() + 43200) / 86400 - (dow + 5) % 7;
    }

    (:weekly)
    hidden function loadWeek() {
        var v = toNum(storeGet("wkKey"));
        mWeekKey = (v == null) ? -1 : v.toNumber();
        v = toNum(storeGet("wkBase"));
        mWeekBase = (v == null) ? 0.0 : v.toFloat();
        v = toNum(storeGet("wkCur"));
        mCur = (v == null) ? 0.0 : v.toFloat();
        mCurStart = toNum(storeGet("wkStart"));
        mCurDone = (storeGet("wkDone") == true);
        var key = weekKey();
        if (key != mWeekKey) {
            // Last saved in an earlier week: whatever was in progress then belongs to that week.
            mCur = 0.0;
            mCurDone = true;
        }
        checkWeek(key);
    }

    (:weekly)
    hidden function saveWeek() {
        try {
            storeSet("wkKey", mWeekKey);
            storeSet("wkBase", mWeekBase);
            storeSet("wkCur", mCur);
            storeSet("wkStart", mCurStart);
            storeSet("wkDone", mCurDone);
        } catch (e) {
            // storage full or unavailable: the weekly total is only a nicety
        }
    }

    // A new week starts from zero; an activity in progress at midnight carries into it.
    (:weekly)
    hidden function checkWeek(key) {
        if (key != mWeekKey) {
            mWeekBase = 0.0;
            mWeekKey = key;
        }
    }

    // Adds the activity in progress (if not yet counted) to this week's total.
    (:weekly)
    hidden function finishActivity() {
        if (!mCurDone) {
            mWeekBase += mCur;
            mCur = 0.0;
            mCurDone = true;
            saveWeek();
        }
    }

    (:weekly)
    hidden function trackWeek(info, calories) {
        if (mTick % 60 == 0) {
            checkWeek(weekKey());
        }
        mTick++;
        if (!(info has :startTime) || info.startTime == null) {
            return;
        }
        var start = info.startTime.value();
        if (mCurStart == null || start != mCurStart) {
            // A new activity: the previous one counts in full, even if it was never reset.
            finishActivity();
            mCurStart = start;
            mCurDone = false;
            mCur = 0.0;
            saveWeek();
        }
        if (mCurDone) {
            return;      // saved or discarded: its calories are in mWeekBase
        }
        mCur = calories.toFloat();
        if (mTick % 60 == 0) {
            saveWeek();
        }
    }

    // Servings earned this week, including the activity in progress.
    (:weekly)
    hidden function weekCount() {
        return (mWeekBase + (mCurDone ? 0.0 : mCur)) / mKcal;
    }

    (:weekly)
    function onTimerStop() {
        saveWeek();
    }

    (:weekly)
    function onTimerPause() {
        saveWeek();
    }

    // The activity was saved or discarded.
    (:weekly)
    function onTimerReset() {
        finishActivity();
    }

    (:noweekly)
    hidden function loadWeek() {
    }

    (:noweekly)
    hidden function trackWeek(info, calories) {
    }

    (:noweekly)
    hidden function weekCount() {
        return 0.0;
    }

    // On devices that keep bitmaps in the app heap (before CIQ 4), large bitmaps do not fit in
    // a small data field's memory: pick the largest size whose two bitmaps (colour + ghost)
    // leave enough free. Measured in the simulator: about 0.85 bytes per pixel of the colour
    // bitmap (4-bit colour + 2-bit ghost), plus a few hundred bytes.
    hidden function maxSizeForMemory() {
        var last = FOOD_HEIGHTS.size() - 1;
        if (Graphics has :createBufferedBitmap) {
            return last;
        }
        var free = System.getSystemStats().freeMemory;
        for (var i = last; i > 0; i--) {
            var h = FOOD_HEIGHTS[i];
            var need = h * h * FOOD_ASPECT[mFood] * 0.85 + 300;
            if (need < free * 0.65 && free - need > 1500) {
                return i;
            }
        }
        return 0;
    }

    function compute(info) {
        var calories = 0;
        if (info has :calories && info.calories != null) {
            calories = info.calories;
        }
        mCount = calories / mKcal;
        if (mRecordField != null) {
            mRecordField.setData(mCount.toFloat());
            mSessionField.setData(mCount.toFloat());
        }
        trackWeek(info, calories);

        var whole = mCount.toNumber();
        if (mLastWhole >= 0 && whole > mLastWhole) {
            celebrate(whole);
        }
        mLastWhole = whole;
        return mCount;
    }

    // A new whole slice was earned: pop up an alert (where supported) and beep/buzz.
    hidden function celebrate(whole) {
        if (WatchUi.DataField has :showAlert) {
            showAlert(new PizzaAlert(whole, mColor, FOOD_ALERT[mFood]));
        }
        if (Toybox has :Attention) {
            if (Attention has :playTone) {
                Attention.playTone(Attention.TONE_SUCCESS);
            }
            if (Attention has :vibrate) {
                Attention.vibrate([new Attention.VibeProfile(60, 400)]);
            }
        }
    }

    function onLayout(dc) {
        setupField(dc.getWidth(), dc.getHeight(), getObscurityFlags());
    }

    hidden function setupField(w, h, flags) {
        mW = w;
        mH = h;
        var s = System.getDeviceSettings();
        var sw = s.screenWidth;
        var sh = s.screenHeight;
        mRound = (s has :screenShape) && s.screenShape != System.SCREEN_SHAPE_RECTANGLE;
        mFx = ((flags & OBSCURE_LEFT) != 0) ? 0 : (((flags & OBSCURE_RIGHT) != 0) ? sw - w : (sw - w) / 2);
        mFy = ((flags & OBSCURE_TOP) != 0) ? 0 : (((flags & OBSCURE_BOTTOM) != 0) ? sh - h : (sh - h) / 2);
        mScx = sw / 2.0;
        mScy = sh / 2.0;
        var r = sw / 2.0 * 0.97;
        mR2 = r * r;

        mCx = w / 2.0;
        mCy = h / 2.0;
        mVw = w.toFloat();
        mVh = h.toFloat();
        if (mRound) {
            // Visible rows along the field's centre column, then visible columns along the
            // centre of those rows: content is centred there instead of in the field.
            var half = chord(mFx + mCx - mScx);
            var top = max(0, mScy - half - mFy);
            var bottom = min(h, mScy + half - mFy);
            mCy = (top + bottom) / 2.0;
            mVh = bottom - top;
            half = chord(mFy + mCy - mScy);
            var left = max(0, mScx - half - mFx);
            var right = min(w, mScx + half - mFx);
            mCx = (left + right) / 2.0;
            mVw = right - left;
        }
    }

    // Half the length of the screen circle's chord at distance d from its centre.
    hidden function chord(d) {
        var q = mR2 - d * d;
        return q > 0 ? Math.sqrt(q) : 0.0;
    }

    hidden function max(a, b) {
        return a > b ? a : b;
    }

    hidden function min(a, b) {
        return a < b ? a : b;
    }

    function onUpdate(dc) {
        if (mW != dc.getWidth() || mH != dc.getHeight()) {
            setupField(dc.getWidth(), dc.getHeight(), getObscurityFlags());
        }
        drawField(dc);
    }

    hidden function drawField(dc) {
        var bg = getBackgroundColor();
        mFg = (bg == Graphics.COLOR_BLACK) ? Graphics.COLOR_WHITE : Graphics.COLOR_BLACK;
        dc.setColor(bg, bg);
        dc.fillRectangle(mOx, mOy, mW, mH);

        var n = mCount;
        if (n <= 0.01) {
            drawStart(dc);
        } else if (n <= 3.0) {
            drawRow(dc, n);
        } else {
            drawSliceAndText(dc, 1.0, "x " + n.format("%.1f"), false);
        }
    }

    // Make the bitmaps of size index i the loaded ones.
    hidden function load(i) {
        if (i != mLoaded) {
            mColor = null;
            mGhost = null;
            mColor = WatchUi.loadResource(foodResource(mFood, i, false));
            mGhost = WatchUi.loadResource(foodResource(mFood, i, true));
            mLoaded = i;
        }
    }

    // Is a point of the field (field coordinates) on the visible part of the screen?
    hidden function visible(px, py) {
        if (!mRound) {
            return true;
        }
        var dx = mFx + px - mScx;
        var dy = mFy + py - mScy;
        return dx * dx + dy * dy <= mR2;
    }

    // Does a slice of height h at x (vertically centred) stay on screen?
    hidden function sliceVisible(x, h) {
        var w = h * FOOD_ASPECT[mFood];
        var y = mCy - h / 2.0;
        if (mFood == 0) {
            return visible(x + 0.03 * w, y + 0.95 * h)       // tip
                && visible(x + 0.85 * w, y + 0.02 * h)       // top of the crust
                && visible(x + w, y + 0.88 * h)              // bottom of the crust
                && visible(x + 0.5 * w, y + h);
        }
        return visible(x + 0.08 * w, y + 0.1 * h) && visible(x + 0.92 * w, y + 0.1 * h)
            && visible(x + 0.08 * w, y + 0.92 * h) && visible(x + 0.92 * w, y + 0.92 * h);
    }

    // Up to three servings side by side; the last one fills up as calories are burned.
    hidden function drawRow(dc, n) {
        var k = n.toNumber();      // ceil (Math.ceil is missing on epix)
        if (k < n) {
            k++;
        }
        if (k < 1) {
            k = 1;
        }
        var i = mMaxIdx;
        for (; i > 0; i--) {
            var h = FOOD_HEIGHTS[i];
            var w = h * FOOD_ASPECT[mFood];
            var x0 = mCx - w * k / 2.0;
            if (w * k <= mVw * 0.96 && h <= mVh * 0.85
                    && sliceVisible(x0, h) && sliceVisible(x0 + w * (k - 1), h)) {
                break;
            }
        }
        load(i);
        var sw = mColor.getWidth();
        var x = mOx + (mCx - sw * k / 2.0).toNumber();
        var y = mOy + (mCy - mColor.getHeight() / 2.0).toNumber();
        for (var j = 0; j < k; j++) {
            var frac = n - j;
            drawFood(dc, x, y, frac > 1.0 ? 1.0 : frac, mColor, mGhost, FOOD_FILL[mFood]);
            x += sw;
        }
    }

    // The start screen: "Pizza? Go!Go!", and this week's total when there is room.
    hidden function drawStart(dc) {
        var text = FOOD_NAME[mFood] + "?\nGo!Go!";
        var wk = weekCount();
        if (wk >= 0.05) {
            var s = (wk < 10) ? wk.format("%.1f") : wk.toNumber().toString();
            if (drawSliceAndText(dc, 0.0, text + "\nThis week: " + s, true)
                    || drawSliceAndText(dc, 0.0, text + "\nWeek: " + s, true)) {
                return;
            }
        }
        drawSliceAndText(dc, 0.0, text, false);
    }

    // One food with text beside it; falls back to text only when there is no room. With
    // strict, draws nothing and returns false instead.
    hidden function drawSliceAndText(dc, frac, text, strict) {
        var font = TEXT_FONTS[TEXT_FONTS.size() - 1];
        var tw = 0;
        var th = 0;
        var idx = -1;
        // Multi-line text is tall, so let the food be smaller next to it.
        var multi = text.find("\n") != null;
        var minRatio = multi ? 0.45 : 0.7;
        // How far from the centre line the text's right edge must stay on screen.
        var edge = (multi && text.substring(text.find("\n") + 1, text.length()).find("\n") != null) ? 0.5 : 0.4;
        for (var f = 0; f < TEXT_FONTS.size() && idx < 0; f++) {
            font = TEXT_FONTS[f];
            var dims = dc.getTextDimensions(text, font);
            tw = dims[0];
            th = dims[1];
            for (var i = mMaxIdx; i >= 0; i--) {
                var h = FOOD_HEIGHTS[i];
                if (h < th * minRatio) {
                    break;
                }
                var w = h * FOOD_ASPECT[mFood];
                var total = w + h * 0.1 + tw;
                var x0 = mCx - total / 2.0;
                if (total <= mVw * 0.96 && h <= mVh * 0.85 && th <= mVh && sliceVisible(x0, h)
                        && visible(x0 + total, mCy - th * edge) && visible(x0 + total, mCy + th * edge)) {
                    idx = i;
                    break;
                }
            }
        }
        if (idx < 0 && strict) {
            return false;
        }
        dc.setColor(mFg, Graphics.COLOR_TRANSPARENT);
        if (idx < 0) {
            if (frac <= 0.0 && (th > mVh || tw > mVw * 0.96)) {
                // "Pizza? Go!Go!" does not fit: show an empty slice instead.
                drawRow(dc, 0.0);
                return true;
            }
            dc.drawText(mOx + mCx, mOy + mCy, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return true;
        }
        load(idx);
        var sw = mColor.getWidth();
        var gap = mColor.getHeight() / 10;
        var x = mOx + (mCx - (sw + gap + tw) / 2.0).toNumber();
        drawFood(dc, x, mOy + (mCy - mColor.getHeight() / 2.0).toNumber(), frac, mColor, mGhost, FOOD_FILL[mFood]);
        dc.setColor(mFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + sw + gap + tw / 2, mOy + mCy, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        return true;
    }
}

// Shown for a few seconds when a new whole serving is earned (CIQ 3.2+ devices).
class PizzaAlert extends WatchUi.DataFieldAlert {

    hidden var mCount;
    hidden var mSlice;   // the data field's loaded food bitmap (no extra memory), or null
    hidden var mTitle;   // "+1 Slice!"

    function initialize(count, slice, title) {
        DataFieldAlert.initialize();
        mCount = count;
        mSlice = slice;
        mTitle = title;
    }

    function onUpdate(dc) {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();
        if (mSlice != null) {
            dc.drawBitmap((w - mSlice.getWidth()) / 2, h * 0.52 - mSlice.getHeight(), mSlice);
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.64, Graphics.FONT_MEDIUM, mTitle, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(w / 2, h * 0.78, Graphics.FONT_SMALL, mCount + " earned", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
