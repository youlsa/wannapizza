using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.Math;
using Toybox.Attention;
using Toybox.FitContributor;
using Toybox.System;

const CALORIES_PER_SLICE = 288.0;

class wannapizzaView extends WatchUi.DataField {

    hidden var mPizzas = 0.0;
    hidden var mLastWhole = -1;        // -1 until the first compute(), so no alert on start-up
    hidden var mRecordField;           // per-second chart in Garmin Connect
    hidden var mSessionField;          // total in the activity summary
    hidden var mFg;
    hidden var mGhost;
    hidden var mGhostLine;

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

    hidden const TEXT_FONTS = [Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL,
                               Graphics.FONT_TINY, Graphics.FONT_XTINY];

    function initialize(foodnum) {
        DataField.initialize();
        mRecordField = createField("Guilt-free Pizzas", 0, FitContributor.DATA_TYPE_FLOAT,
            {:mesgType => FitContributor.MESG_TYPE_RECORD, :units => "slices"});
        mSessionField = createField("Total Pizzas", 1, FitContributor.DATA_TYPE_FLOAT,
            {:mesgType => FitContributor.MESG_TYPE_SESSION, :units => "slices"});
        mRecordField.setData(0.0);
        mSessionField.setData(0.0);
    }

    function compute(info) {
        var calories = 0;
        if (info has :calories && info.calories != null) {
            calories = info.calories;
        }
        mPizzas = calories / CALORIES_PER_SLICE;
        mRecordField.setData(mPizzas.toFloat());
        mSessionField.setData(mPizzas.toFloat());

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
            showAlert(new PizzaAlert(whole));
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
        var r = sw / 2.0 * 0.96;
        mR2 = r * r;
    }

    function onUpdate(dc) {
        if (mW != dc.getWidth() || mH != dc.getHeight()) {
            setupField(dc.getWidth(), dc.getHeight(), getObscurityFlags());
        }
        drawField(dc);
    }

    hidden function drawField(dc) {
        var bg = getBackgroundColor();
        var dark = (bg == Graphics.COLOR_BLACK);
        mFg = dark ? Graphics.COLOR_WHITE : Graphics.COLOR_BLACK;
        mGhost = dark ? 0x3A3A3A : 0xDDDDDD;
        mGhostLine = dark ? 0x6A6A6A : 0xAAAAAA;
        dc.setColor(bg, bg);
        dc.fillRectangle(mOx, mOy, mW, mH);
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }

        var n = mPizzas;
        if (n <= 0.01) {
            drawSliceAndText(dc, 0.0, "Pizza?\nGo!Go!");
        } else if (n <= 3.0) {
            drawRow(dc, n);
        } else {
            drawSliceAndText(dc, 1.0, "x " + n.format("%.1f"));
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

    // Slice of height sh starting at x0; the content ends at x1 with either another slice
    // or (textH > 0) a line of text.
    hidden function fits(x0, x1, sh, textH) {
        var y = (mH - sh) / 2;
        var sw = sh * PizzaArt.ASPECT;
        if (!(visible(x0, y + 0.22 * sh) && visible(x0, y + 0.32 * sh)
                && visible(x0 + sw / 2, y) && visible(x0 + sw / 2, y + sh))) {
            return false;
        }
        if (textH > 0) {
            return visible(x1, mH / 2 - textH * 0.35) && visible(x1, mH / 2 + textH * 0.35);
        }
        return visible(x1, y + 0.22 * sh) && visible(x1, y + 0.32 * sh)
            && visible(x1 - sw / 2, y) && visible(x1 - sw / 2, y + sh);
    }

    // Up to three slices side by side; the last one fills up as calories are burned.
    hidden function drawRow(dc, n) {
        var k = Math.ceil(n).toNumber();
        var gap = 0.12;
        var units = PizzaArt.ASPECT * k + gap * (k - 1);
        var sh = mW * 0.94 / units;
        if (sh > mH * 0.72) {
            sh = mH * 0.72;
        }
        for (var i = 0; i < 15 && !fits((mW - sh * units) / 2, (mW + sh * units) / 2, sh, 0); i++) {
            sh *= 0.9;
        }
        var x = mOx + (mW - sh * units) / 2;
        var y = mOy + (mH - sh) / 2;
        for (var i = 0; i < k; i++) {
            var frac = n - i;
            if (frac > 1.0) {
                frac = 1.0;
            }
            PizzaArt.drawSlice(dc, x, y, sh, frac, mGhost, mGhostLine);
            x += sh * (PizzaArt.ASPECT + gap);
        }
    }

    // One slice with text beside it; falls back to text only when there is no room.
    hidden function drawSliceAndText(dc, frac, text) {
        var font = TEXT_FONTS[TEXT_FONTS.size() - 1];
        var tw = 0;
        var th = 0;
        var sh = 0;
        var ok = false;
        for (var f = 0; f < TEXT_FONTS.size() && !ok; f++) {
            font = TEXT_FONTS[f];
            var dims = dc.getTextDimensions(text, font);
            tw = dims[0];
            th = dims[1];
            sh = (mW * 0.94 - tw) / (PizzaArt.ASPECT + 0.15);
            if (sh > mH * 0.72) {
                sh = mH * 0.72;
            }
            for (var i = 0; i < 15 && sh >= th * 0.8; i++) {
                var total = sh * (PizzaArt.ASPECT + 0.15) + tw;
                if (fits((mW - total) / 2, (mW + total) / 2, sh, th)) {
                    ok = true;
                    break;
                }
                sh *= 0.9;
            }
        }
        dc.setColor(mFg, Graphics.COLOR_TRANSPARENT);
        if (!ok || sh < 12) {
            dc.drawText(mOx + mW / 2, mOy + mH / 2, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var sw = PizzaArt.sliceWidth(sh);
        var gap = sh * 0.15;
        var x = mOx + (mW - (sw + gap + tw)) / 2;
        PizzaArt.drawSlice(dc, x, mOy + (mH - sh) / 2, sh, frac, mGhost, mGhostLine);
        dc.setColor(mFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + sw + gap + tw / 2, mOy + mH / 2, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

// Shown for a few seconds when a new whole slice is earned (CIQ 3.2+ devices).
class PizzaAlert extends WatchUi.DataFieldAlert {

    hidden var mCount;

    function initialize(count) {
        DataFieldAlert.initialize();
        mCount = count;
    }

    function onUpdate(dc) {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        var w = dc.getWidth();
        var h = dc.getHeight();
        var sh = h * 0.40;
        PizzaArt.drawSlice(dc, (w - PizzaArt.sliceWidth(sh)) / 2, h * 0.12, sh, 1.0, 0, 0);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.64, Graphics.FONT_MEDIUM, "+1 Slice!", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(w / 2, h * 0.78, Graphics.FONT_SMALL, mCount + " earned", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
