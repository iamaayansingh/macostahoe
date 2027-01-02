// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// Modified by: Aayan Singh (2026-12-21)
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.

// SPDX-License-Identifier: GPL-3.0-or-later
// Menu bar battery indicator rendered with a single pure QtQuick Canvas.
// Zero OpacityMask / ShaderEffectSource / FBO layers — immune to Wayland texture loss.
//   - Percentage with "%" on the left
//   - Yellow (#ffcc00) when Low Power Mode is enabled
//   - Plugged in / charging (when Low Power Mode is off):
//       * indicatorStyle === "bolt": normal ink fill + tall outlined bolt cutout
//       * indicatorStyle === "green" (default): green (#34c759) fill (+ small bolt while charging)
//   - Red    (#ff3b30) when battery is low (<= 20% and not plugged/charging)
//   - Normal foreground ink (white on dark / dark on light) otherwise
import QtQuick
import QtQuick.Window
import "ControlStyle.js" as Style

Item {
    id: glyph
    objectName: "batteryGlyph"
    property real percent: 0
    property bool charging: false
    property bool plugged: false
    readonly property bool showPlug: plugged && !charging
    property bool lowPower: false
    property bool showPercent: true
    // "green" (old), "bolt" (old outlined capsule with tall cutout bolt), or "tahoe" (new solid rounded pill with tall bold solid bolt + cutout halo)
    property string indicatorStyle: "tahoe"
    property color color: "white"

    readonly property real level: Math.max(0, Math.min(100, Number(percent) || 0))
    readonly property bool onPower: charging || plugged
    readonly property bool showTahoePill: onPower && !lowPower && indicatorStyle === "tahoe"
    readonly property bool showWhiteBolt: onPower && !lowPower && indicatorStyle === "bolt"
    readonly property bool lowBattery: !onPower && level <= 20
    readonly property color fillColor: lowPower
        ? "#ffcc00"
        : onPower
            ? ((showWhiteBolt || showTahoePill) ? glyph.color : "#34c759")
            : lowBattery
                ? "#ff3b30"
                : glyph.color
    readonly property string caption: showPercent ? (Math.round(level) + "%") : ""

    property real animatedLevel: level
    property color animatedFillColor: fillColor
    Behavior on animatedLevel { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    Behavior on animatedFillColor { ColorAnimation { duration: 180 } }

    implicitWidth: row.implicitWidth
    implicitHeight: Math.max(captionText.implicitHeight, 20)

    Row {
        id: row
        anchors.centerIn: parent
        spacing: glyph.showPercent ? 5 : 0

        Text {
            id: captionText
            objectName: "batteryGlyphCaption"
            visible: glyph.showPercent
            anchors.verticalCenter: parent.verticalCenter
            text: glyph.caption
            color: glyph.color
            font.family: Style.family
            font.pixelSize: 12
            font.weight: Font.Medium
            renderType: Text.QtRendering
        }

        // Extra vertical room (20px for 13.6px Tahoe / 12px classic body) so the tall bolt tips never clip.
        Canvas {
            id: canvas
            objectName: "batteryFill"
            anchors.verticalCenter: parent.verticalCenter
            width: 29
            height: 20
            antialiasing: true
            renderStrategy: Canvas.Cooperative

            readonly property real _level: glyph.animatedLevel
            readonly property color _fill: glyph.animatedFillColor
            readonly property color _ink: glyph.color
            readonly property bool _charging: glyph.charging
            readonly property bool _boltMode: glyph.showWhiteBolt
            readonly property bool _tahoeMode: glyph.showTahoePill

            on_LevelChanged: requestPaint()
            on_FillChanged: requestPaint()
            on_InkChanged: requestPaint()
            on_ChargingChanged: requestPaint()
            on_BoltModeChanged: requestPaint()
            on_TahoeModeChanged: requestPaint()
            onVisibleChanged: if (visible) requestPaint()
            Component.onCompleted: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.clearRect(0, 0, width, height);
                ctx.save();

                // Keep helper coords crisp inside the 29x20 logical box (12px classic body centered vertically at y=4).
                const bx = 0.8;
                const bw = 23.0;
                const bh = 12.0;
                const by = (height - bh) / 2;
                const br = 3.4;

                function roundRectPath(x, y, w, h, r) {
                    const rr = Math.min(r, w / 2, h / 2);
                    ctx.beginPath();
                    ctx.moveTo(x + rr, y);
                    ctx.lineTo(x + w - rr, y);
                    ctx.quadraticCurveTo(x + w, y, x + w, y + rr);
                    ctx.lineTo(x + w, y + h - rr);
                    ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h);
                    ctx.lineTo(x + rr, y + h);
                    ctx.quadraticCurveTo(x, y + h, x, y + h - rr);
                    ctx.lineTo(x, y + rr);
                    ctx.quadraticCurveTo(x, y, x + rr, y);
                    ctx.closePath();
                }

                function boltPath(cx, cy, w, h) {
                    const x0 = cx - w / 2;
                    const y0 = cy - h / 2;
                    ctx.beginPath();
                    ctx.moveTo(x0 + w * 0.62, y0 + h * 0.00);
                    ctx.lineTo(x0 + w * 0.06, y0 + h * 0.56);
                    ctx.lineTo(x0 + w * 0.46, y0 + h * 0.56);
                    ctx.lineTo(x0 + w * 0.36, y0 + h * 1.00);
                    ctx.lineTo(x0 + w * 0.94, y0 + h * 0.44);
                    ctx.lineTo(x0 + w * 0.54, y0 + h * 0.44);
                    ctx.closePath();
                }

                const outlineAlpha = _boltMode ? 0.78 : 0.60;
                const outlineColor = Qt.rgba(_ink.r, _ink.g, _ink.b, outlineAlpha);

                // macOS Tahoe charging icon: full-size solid rounded pill + tall bold solid bolt framed by a clean cutout halo
                if (_tahoeMode) {
                    const tx = 0.6;
                    const tw = 23.4;
                    const th = 13.6;
                    const ty = (height - th) / 2;
                    const tr = 4.4;
                    const tcx = tx + tw / 2;
                    const tcy = ty + th / 2;

                    // Solid pill body
                    roundRectPath(tx, ty, tw, th, tr);
                    ctx.fillStyle = _ink;
                    ctx.fill();

                    // Right terminal nub (rounded D-cap tucked cleanly beside the pill)
                    roundRectPath(tx + tw + 0.55, ty + (th - 5.4) / 2, 2.0, 5.4, 1.0);
                    ctx.fillStyle = Qt.rgba(_ink.r, _ink.g, _ink.b, 0.72);
                    ctx.fill();

                    // Punch a crisp transparent outline around the tall bold bolt, splitting the pill cleanly into two halves
                    const boltW = 12.2;
                    const boltH = 17.6;
                    ctx.save();
                    ctx.globalCompositeOperation = "destination-out";
                    boltPath(tcx, tcy, boltW, boltH);
                    ctx.lineJoin = "round";
                    ctx.lineCap = "round";
                    ctx.lineWidth = 3.0;
                    ctx.strokeStyle = "rgba(0,0,0,1)";
                    ctx.stroke();
                    ctx.fillStyle = "rgba(0,0,0,1)";
                    ctx.fill();
                    ctx.restore();

                    // Paint solid white bolt inside the cutout halo, protruding slightly past top & bottom edges
                    boltPath(tcx, tcy, boltW, boltH);
                    ctx.lineJoin = "round";
                    ctx.fillStyle = _ink;
                    ctx.fill();
                    ctx.restore();
                    return;
                }

                // 1. Capsule outline
                roundRectPath(bx + 0.5, by + 0.5, bw - 1.0, bh - 1.0, br);
                ctx.lineWidth = 1.25;
                ctx.strokeStyle = outlineColor;
                ctx.stroke();

                // 2. Right terminal nub
                roundRectPath(bx + bw + 1.0, by + (bh - 4.5) / 2, 1.5, 4.5, 0.75);
                ctx.fillStyle = outlineColor;
                ctx.fill();

                // 3. Proportional inner charge fill bar
                const inset = 2.0;
                const maxFillW = bw - inset * 2;
                if (_level > 0) {
                    const fw = Math.max(2.5, maxFillW * (_level / 100.0));
                    roundRectPath(bx + inset, by + inset, fw, bh - inset * 2, 1.8);
                    ctx.fillStyle = _fill;
                    ctx.fill();
                }

                // 4. Charging / Plugged bolt indicator
                const cx = bx + bw / 2;
                const cy = by + bh / 2;
                if (_boltMode) {
                    // Punch a clean transparent border right through BOTH capsule outline and fill.
                    ctx.save();
                    ctx.globalCompositeOperation = "destination-out";
                    boltPath(cx, cy, 9.6, 15.0);
                    ctx.lineJoin = "round";
                    ctx.lineWidth = 2.6;
                    ctx.strokeStyle = "rgba(0,0,0,1)";
                    ctx.stroke();
                    ctx.fillStyle = "rgba(0,0,0,1)";
                    ctx.fill();
                    ctx.restore();

                    // Paint solid foreground bolt centered cleanly inside the cutout.
                    boltPath(cx, cy, 9.6, 15.0);
                    ctx.fillStyle = _ink;
                    ctx.fill();
                } else if (_charging) {
                    // Subtle dark bolt inside green charging capsule.
                    boltPath(cx, cy, 5.8, 8.8);
                    ctx.fillStyle = "#0b2e13";
                    ctx.fill();
                }

                ctx.restore();
            }

            // Compatibility placeholders for existing objectName references.
            Item { objectName: "batteryGlyphBolt"; visible: glyph.charging && !glyph.showWhiteBolt; width: 0; height: 0 }
            Item { objectName: "batteryGlyphPlug"; visible: false; width: 0; height: 0 }
            Item { objectName: "batteryGlyphWhiteBolt"; visible: glyph.showWhiteBolt; width: 0; height: 0 }
        }
    }
}
