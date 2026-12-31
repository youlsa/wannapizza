using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.Math;
using Toybox.Attention;
using Toybox.FitContributor;
using Toybox.System;

using Toybox.Application;
using Toybox.Lang;

const DEFAULT_KCAL_PER_SLICE = 288.0;
const SLICES_PER_PIZZA = 8.0;    // for the "whole pizzas" total in Garmin Connect

// The "Calories per slice" setting (resources/settings), or the default if it is unset or invalid.
function readKcalPerSlice() {
    var v = null;
    try {
        if (Application has :Properties) {
            v = Application.Properties.getValue("kcalPerSlice");
        } else {
            v = Application.getApp().getProperty("kcalPerSlice");
        }
    } catch (e) {
        v = null;
    }
    if (v instanceof Lang.String) {
        v = v.toFloat();
    }
    if ((v instanceof Lang.Number || v instanceof Lang.Float || v instanceof Lang.Long || v instanceof Lang.Double) && v >= 10) {
        return v.toFloat();
    }
    return DEFAULT_KCAL_PER_SLICE;
}

// Slice bitmaps come in these heights (resources/drawables/slice<h>.png and ghost<h>.png).
// Width is about 1.5 x height; the tip is at the bottom left, the crust on the right.
const SLICE_HEIGHTS = [18, 24, 32, 42, 54, 70, 90, 116];
const SLICE_ASPECT = 1.5;

// Radius (as a share of the tip-to-crust distance) that holds 0%, 10%, ... 100% of the
// slice's area, measured on the slice art; drawSlice interpolates between them.
const ARC_R = [0.0, 0.234, 0.364, 0.467, 0.558, 0.637, 0.709, 0.776, 0.838, 0.898, 1.0];

// Devices with bitmap transparency use the same slices on any background.
(:transparent)
function sliceResource(i, ghost, dark) {
    if (ghost) {
        return [Rez.Drawables.ghost18, Rez.Drawables.ghost24, Rez.Drawables.ghost32, Rez.Drawables.ghost42,
                Rez.Drawables.ghost54, Rez.Drawables.ghost70, Rez.Drawables.ghost90, Rez.Drawables.ghost116][i];
    }
    return [Rez.Drawables.slice18, Rez.Drawables.slice24, Rez.Drawables.slice32, Rez.Drawables.slice42,
            Rez.Drawables.slice54, Rez.Drawables.slice70, Rez.Drawables.slice90, Rez.Drawables.slice116][i];
}

// Connect IQ 1.x devices have no bitmap transparency: their slices are flattened onto white,
// with copies flattened onto black for dark backgrounds (resources-ciq1, art/flatten_ciq1.py).
// The black copies stop at 70 px (most of these devices cannot load larger ones anyway), so
// the two largest sizes fall back to it; drawing code uses the loaded bitmap's own size.
(:ciq1)
function sliceResource(i, ghost, dark) {
    if (dark) {
        if (ghost) {
            return [Rez.Drawables.ghostb18, Rez.Drawables.ghostb24, Rez.Drawables.ghostb32, Rez.Drawables.ghostb42,
                    Rez.Drawables.ghostb54, Rez.Drawables.ghostb70, Rez.Drawables.ghostb70, Rez.Drawables.ghostb70][i];
        }
        return [Rez.Drawables.sliceb18, Rez.Drawables.sliceb24, Rez.Drawables.sliceb32, Rez.Drawables.sliceb42,
                Rez.Drawables.sliceb54, Rez.Drawables.sliceb70, Rez.Drawables.sliceb70, Rez.Drawables.sliceb70][i];
    }
    if (ghost) {
        return [Rez.Drawables.ghost18, Rez.Drawables.ghost24, Rez.Drawables.ghost32, Rez.Drawables.ghost42,
                Rez.Drawables.ghost54, Rez.Drawables.ghost70, Rez.Drawables.ghost90, Rez.Drawables.ghost116][i];
    }
    return [Rez.Drawables.slice18, Rez.Drawables.slice24, Rez.Drawables.slice32, Rez.Drawables.slice42,
            Rez.Drawables.slice54, Rez.Drawables.slice70, Rez.Drawables.slice90, Rez.Drawables.slice116][i];
}

// 1-bit screens: black-and-white slices (resources-mono, art/make_mono.py). The earned slice
// reads on any background; the ghost is the outline only, white on dark and black on light.
(:mono)
function sliceResource(i, ghost, dark) {
    if (ghost) {
        if (dark) {
            return [Rez.Drawables.ghostb18, Rez.Drawables.ghostb24, Rez.Drawables.ghostb32, Rez.Drawables.ghostb42,
                    Rez.Drawables.ghostb54, Rez.Drawables.ghostb70, Rez.Drawables.ghostb90, Rez.Drawables.ghostb116][i];
        }
        return [Rez.Drawables.ghost18, Rez.Drawables.ghost24, Rez.Drawables.ghost32, Rez.Drawables.ghost42,
                Rez.Drawables.ghost54, Rez.Drawables.ghost70, Rez.Drawables.ghost90, Rez.Drawables.ghost116][i];
    }
    return [Rez.Drawables.slice18, Rez.Drawables.slice24, Rez.Drawables.slice32, Rez.Drawables.slice42,
            Rez.Drawables.slice54, Rez.Drawables.slice70, Rez.Drawables.slice90, Rez.Drawables.slice116][i];
}

// Draws a slice at (x, y). frac (0..1) is how much of it is earned: the earned part is drawn
// in colour in a growing arc around the tip, the rest as a grey ghost.
function drawSlice(dc, x, y, frac, color, ghost) {
    if (frac >= 1.0) {
        dc.drawBitmap(x, y, color);
        return;
    }
    if (!(dc has :setClip)) {
        // Old devices cannot clip: show the slice in colour once it is at least half earned.
        dc.drawBitmap(x, y, frac >= 0.5 ? color : ghost);
        return;
    }
    dc.drawBitmap(x, y, ghost);
    if (frac <= 0.0) {
        return;
    }
    // The earned part is what lies within a circle around the tip (bottom left), as if eaten
    // from the middle of the pie outwards, so its edge is a round arc. ARC_R gives the radius
    // that holds the earned share of the slice's area.
    var sw = color.getWidth();
    var sh = color.getHeight();
    var t = frac * 10.0;
    var i = t.toNumber();
    if (i > 9) {
        i = 9;
    }
    var r = 0.97 * sw * (ARC_R[i] + (ARC_R[i + 1] - ARC_R[i]) * (t - i));
    var tx = x + 0.03 * sw;
    var ty = y + 0.95 * sh;
    // one clipped copy of the bitmap per strip of rows, each as wide as the circle there
    var step = sh / 40 + 1;
    for (var row = 0; row < sh; row += step) {
        var dy = ty - (y + row + step / 2.0);
        var q = r * r - dy * dy;
        if (q <= 0) {
            continue;
        }
        var cw = (tx + Math.sqrt(q) - x + 0.5).toNumber();
        if (cw > 0) {
            dc.setClip(x, y + row, cw, step);
            dc.drawBitmap(x, y, color);
        }
    }
    dc.clearClip();
}

class wannapizzaView extends WatchUi.DataField {

    hidden var mPizzas = 0.0;
    hidden var mKcalPerSlice = DEFAULT_KCAL_PER_SLICE;
    hidden var mLastWhole = -1;        // -1 until the first compute(), so no alert on start-up
    hidden var mRecordField;           // per-second chart in Garmin Connect
    hidden var mSessionField;          // total in the activity summary
    hidden var mWholeField;            // whole pizzas (8 slices) in the activity summary
    hidden var mFg;
    hidden var mDark = false;

    // Loaded bitmaps and which size they are (-1: none).
    hidden var mColor = null;
    hidden var mGhost = null;
    hidden var mLoaded = -1;
    hidden var mLoadedDark = false;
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
        // Some old devices (epix) cannot write FIT fields: skip them there instead of crashing.
        if (self has :createField) {
            mRecordField = createField("Pizza slices", 0, FitContributor.DATA_TYPE_FLOAT,
                {:mesgType => FitContributor.MESG_TYPE_RECORD, :units => "slices"});
            mSessionField = createField("Guilt-free slices", 1, FitContributor.DATA_TYPE_FLOAT,
                {:mesgType => FitContributor.MESG_TYPE_SESSION, :units => "slices"});
            mWholeField = createField("Whole pizzas", 2, FitContributor.DATA_TYPE_FLOAT,
                {:mesgType => FitContributor.MESG_TYPE_SESSION, :units => "pizzas"});
            mRecordField.setData(0.0);
            mSessionField.setData(0.0);
            mWholeField.setData(0.0);
        }
        mMaxIdx = maxSizeForMemory();
        mKcalPerSlice = readKcalPerSlice();
    }

    // Called by the app when the user changes settings in Garmin Connect.
    function onSettingsChanged() {
        mKcalPerSlice = readKcalPerSlice();
        mLastWhole = -1;    // the slice count jumps; do not celebrate that
    }

    // On devices that keep bitmaps in the app heap (before CIQ 4), large slices do not fit in
    // a small data field's memory: pick the largest size whose two bitmaps (colour + ghost) use
    // at most 60% of the free memory. Measured in the simulator: 0.55-1.05 bytes per pixel.
    hidden function maxSizeForMemory() {
        var last = SLICE_HEIGHTS.size() - 1;
        if (Graphics has :createBufferedBitmap) {
            return last;
        }
        var free = System.getSystemStats().freeMemory;
        for (var i = last; i > 0; i--) {
            var h = SLICE_HEIGHTS[i];
            if (h * h * SLICE_ASPECT * 2 * 1.1 < free * 0.6) {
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
        mPizzas = calories / mKcalPerSlice;
        if (mRecordField != null) {
            mRecordField.setData(mPizzas.toFloat());
            mSessionField.setData(mPizzas.toFloat());
            mWholeField.setData((mPizzas / SLICES_PER_PIZZA).toFloat());
        }

        var whole = mPizzas.toNumber();
        if (mLastWhole >= 0 && whole > mLastWhole) {
            celebrate(whole);
        }
        mLastWhole = whole;
        return mPizzas;
    }

    // A new whole slice was earned: pop up an alert (where supported) and beep/buzz.
    hidden function celebrate(whole) {
        if (WatchUi.DataField has :showAlert) {
            showAlert(new PizzaAlert(whole, mColor));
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
        mDark = (bg == Graphics.COLOR_BLACK);
        mFg = mDark ? Graphics.COLOR_WHITE : Graphics.COLOR_BLACK;
        dc.setColor(bg, bg);
        dc.fillRectangle(mOx, mOy, mW, mH);

        var n = mPizzas;
        if (n <= 0.01) {
            drawSliceAndText(dc, 0.0, "Pizza?\nGo!Go!");
        } else if (n <= 3.0) {
            drawRow(dc, n);
        } else {
            drawSliceAndText(dc, 1.0, "x " + n.format("%.1f"));
        }
    }

    // Make the bitmaps of size index i the loaded ones.
    hidden function load(i) {
        if (i != mLoaded || mDark != mLoadedDark) {
            mColor = null;
            mGhost = null;
            mColor = WatchUi.loadResource(sliceResource(i, false, mDark));
            mGhost = WatchUi.loadResource(sliceResource(i, true, mDark));
            mLoaded = i;
            mLoadedDark = mDark;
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
        var w = h * SLICE_ASPECT;
        var y = mCy - h / 2.0;
        return visible(x + 0.03 * w, y + 0.95 * h)       // tip
            && visible(x + 0.85 * w, y + 0.02 * h)       // top of the crust
            && visible(x + w, y + 0.88 * h)              // bottom of the crust
            && visible(x + 0.5 * w, y + h);
    }

    // Up to three slices side by side; the last one fills up as calories are burned.
    hidden function drawRow(dc, n) {
        // Round up by hand: Math.ceil is missing on some old devices (epix).
        var k = n.toNumber();
        if (k < n) {
            k += 1;
        }
        if (k < 1) {
            k = 1;
        }
        var i = mMaxIdx;
        for (; i > 0; i--) {
            var h = SLICE_HEIGHTS[i];
            var w = h * SLICE_ASPECT;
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
            drawSlice(dc, x, y, frac > 1.0 ? 1.0 : frac, mColor, mGhost);
            x += sw;
        }
    }

    // One slice with text beside it; falls back to text only when there is no room.
    hidden function drawSliceAndText(dc, frac, text) {
        var font = TEXT_FONTS[TEXT_FONTS.size() - 1];
        var tw = 0;
        var th = 0;
        var idx = -1;
        // Two-line text is tall, so let the slice be smaller next to it.
        var minRatio = (text.find("\n") != null) ? 0.45 : 0.7;
        for (var f = 0; f < TEXT_FONTS.size() && idx < 0; f++) {
            font = TEXT_FONTS[f];
            var dims = dc.getTextDimensions(text, font) as Lang.Array<Lang.Number>;
            tw = dims[0];
            th = dims[1];
            for (var i = mMaxIdx; i >= 0; i--) {
                var h = SLICE_HEIGHTS[i];
                if (h < th * minRatio) {
                    break;
                }
                var w = h * SLICE_ASPECT;
                var total = w + h * 0.1 + tw;
                var x0 = mCx - total / 2.0;
                if (total <= mVw * 0.96 && h <= mVh * 0.85 && th <= mVh && sliceVisible(x0, h)
                        && visible(x0 + total, mCy - th * 0.4) && visible(x0 + total, mCy + th * 0.4)) {
                    idx = i;
                    break;
                }
            }
        }
        dc.setColor(mFg, Graphics.COLOR_TRANSPARENT);
        if (idx < 0) {
            if (frac <= 0.0 && (th > mVh || tw > mVw * 0.96)) {
                // "Pizza? Go!Go!" does not fit: show an empty slice instead.
                drawRow(dc, 0.0);
                return;
            }
            dc.drawText(mOx + mCx, mOy + mCy, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        load(idx);
        var sw = mColor.getWidth();
        var gap = mColor.getHeight() / 10;
        var x = mOx + (mCx - (sw + gap + tw) / 2.0).toNumber();
        drawSlice(dc, x, mOy + (mCy - mColor.getHeight() / 2.0).toNumber(), frac, mColor, mGhost);
        dc.setColor(mFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + sw + gap + tw / 2, mOy + mCy, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

// Shown for a few seconds when a new whole slice is earned (CIQ 3.2+ devices).
class PizzaAlert extends WatchUi.DataFieldAlert {

    hidden var mCount;
    hidden var mSlice;   // the data field's loaded slice bitmap (no extra memory), or null

    function initialize(count, slice) {
        DataFieldAlert.initialize();
        mCount = count;
        mSlice = slice;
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
        dc.drawText(w / 2, h * 0.64, Graphics.FONT_MEDIUM, "+1 Slice!", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(w / 2, h * 0.78, Graphics.FONT_SMALL, mCount + " earned", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
