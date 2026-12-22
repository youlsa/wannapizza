using Toybox.Graphics;
using Toybox.Math;

// Vector pizza slice: scales to any field size and needs no bitmap memory.
// A slice is drawn tip-down inside a box of width 0.9*h and height h.
module PizzaArt {

    const ASPECT = 0.9;            // slice width / height
    const CRUST = 0xD9822B;
    const CHEESE = 0xFFC72C;
    const PEPPERONI = 0xD62828;
    const PEPPERONI_HI = 0xEE6055;
    const BASIL = 0x3FA34D;
    const OUTLINE = 0x7A3B12;

    function sliceWidth(h) {
        return h * ASPECT;
    }

    // Points of the parabola y = yb - bulge * (1 - t^2) for x in [x0, x1],
    // where t runs from -1 at the slice's left edge to +1 at its right edge.
    function arc(pts, x, w, x0, x1, yb, bulge, segs, reverse) {
        for (var i = 0; i <= segs; i++) {
            var k = reverse ? segs - i : i;
            var px = x0 + (x1 - x0) * k / segs;
            var t = (px - x - w / 2.0) / (w / 2.0);
            pts.add([px, yb - bulge * (1 - t * t)]);
        }
        return pts;
    }

    function outline(dc, pts, pen) {
        dc.setPenWidth(pen);
        var n = pts.size();
        for (var i = 0; i < n; i++) {
            var a = pts[i];
            var b = pts[(i + 1) % n];
            dc.drawLine(a[0], a[1], b[0], b[1]);
        }
        dc.setPenWidth(1);
    }

    // frac: 0..1, how much of the slice is earned (filled from the tip up).
    // ghost: colour of the part not earned yet.
    function drawSlice(dc, x, y, h, frac, ghost, ghostLine) {
        var w = h * ASPECT;
        var segs = h > 60 ? 10 : 6;
        var yc = y + 0.22 * h;                 // crust corners (top edge)
        var yl = yc + 0.10 * h;                // crust corners (bottom edge)

        var crust = arc([], x, w, x, x + w, yc, 0.22 * h, segs, false);
        crust = arc(crust, x, w, x, x + w, yl, 0.12 * h, segs, true);
        var cheese = arc([], x, w, x + 0.02 * w, x + 0.98 * w, yl, 0.12 * h, segs, false);
        cheese.add([x + w / 2.0, y + h]);
        var pen = h > 45 ? (h / 45).toNumber() + 1 : 1;

        if (frac < 1.0) {
            dc.setColor(ghost, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(crust);
            dc.fillPolygon(cheese);
            dc.setColor(ghostLine, Graphics.COLOR_TRANSPARENT);
            outline(dc, crust, pen);
            outline(dc, cheese, pen);
            if (frac <= 0.0) {
                return;
            }
            // Area of a triangle cut from the tip grows with the square of its height.
            var t = h * Math.sqrt(frac);
            dc.setClip(x - pen, y + h - t, w + 2 * pen + 1, t + pen + 1);
        }

        dc.setColor(CRUST, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(crust);
        dc.setColor(CHEESE, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(cheese);

        if (h >= 24) {
            var r = 0.085 * w;
            var peps = [[0.30, 0.42, 1.0], [0.64, 0.40, 1.0], [0.47, 0.62, 1.0], [0.50, 0.80, 0.7]];
            if (h >= 40) {
                dc.setColor(BASIL, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(x + 0.47 * w, y + 0.44 * h, 0.035 * w);
                dc.fillCircle(x + 0.34 * w, y + 0.57 * h, 0.03 * w);
                dc.fillCircle(x + 0.63 * w, y + 0.56 * h, 0.035 * w);
            }
            for (var i = 0; i < peps.size(); i++) {
                var p = peps[i];
                var pr = r * p[2];
                dc.setColor(PEPPERONI, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(x + p[0] * w, y + p[1] * h, pr);
                if (h >= 60) {
                    dc.setColor(PEPPERONI_HI, Graphics.COLOR_TRANSPARENT);
                    dc.fillCircle(x + p[0] * w - pr * 0.3, y + p[1] * h - pr * 0.3, pr * 0.3);
                }
            }
        }

        dc.setColor(OUTLINE, Graphics.COLOR_TRANSPARENT);
        outline(dc, crust, pen);
        outline(dc, cheese, pen);

        if (frac < 1.0) {
            dc.clearClip();
        }
    }
}
