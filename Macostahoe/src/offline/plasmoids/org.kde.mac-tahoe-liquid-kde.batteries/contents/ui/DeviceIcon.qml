// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// Modified by: Aayan Singh (2026-12-21)
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.

// SPDX-License-Identifier: GPL-3.0-or-later
// Crisp vector device silhouettes for the Liquid Glass Batteries widget.
import QtQuick

Canvas {
    id: icon
    property string kind: "laptop"
    property color color: "#ffffff"
    width: 24
    height: 24
    antialiasing: true
    renderStrategy: Canvas.Cooperative

    onKindChanged: requestPaint()
    onColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        const w = width;
        const h = height;
        ctx.reset();
        ctx.clearRect(0, 0, w, h);
        const s = Math.min(w, h);
        const ox = (w - s) / 2;
        const oy = (h - s) / 2;
        ctx.translate(ox, oy);
        ctx.scale(s / 24, s / 24);
        ctx.strokeStyle = icon.color;
        ctx.fillStyle = icon.color;
        ctx.lineCap = "round";
        ctx.lineJoin = "round";

        function rrect(x, y, rw, rh, r) {
            ctx.beginPath();
            ctx.moveTo(x + r, y);
            ctx.lineTo(x + rw - r, y);
            ctx.quadraticCurveTo(x + rw, y, x + rw, y + r);
            ctx.lineTo(x + rw, y + rh - r);
            ctx.quadraticCurveTo(x + rw, y + rh, x + rw - r, y + rh);
            ctx.lineTo(x + r, y + rh);
            ctx.quadraticCurveTo(x, y + rh, x, y + rh - r);
            ctx.lineTo(x, y + r);
            ctx.quadraticCurveTo(x, y, x + r, y);
            ctx.closePath();
        }

        if (kind === "laptop") {
            ctx.lineWidth = 1.8;
            rrect(4, 5.5, 16, 10.5, 1.8);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(2, 18.2);
            ctx.lineTo(22, 18.2);
            ctx.lineWidth = 2.0;
            ctx.stroke();
        } else if (kind === "phone") {
            ctx.lineWidth = 1.8;
            rrect(6.5, 2.5, 11, 19, 2.6);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(10.2, 5.0);
            ctx.lineTo(13.8, 5.0);
            ctx.lineWidth = 1.5;
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(10.0, 19.0);
            ctx.lineTo(14.0, 19.0);
            ctx.lineWidth = 1.3;
            ctx.stroke();
        } else if (kind === "tablet") {
            ctx.lineWidth = 1.8;
            rrect(4.2, 2.8, 15.6, 18.4, 2.2);
            ctx.stroke();
            ctx.beginPath();
            ctx.arc(12, 18.6, 0.9, 0, Math.PI * 2);
            ctx.fill();
        } else if (kind === "headphones") {
            ctx.lineWidth = 2.0;
            ctx.beginPath();
            ctx.arc(12, 12.5, 7.2, Math.PI, 0, false);
            ctx.stroke();
            rrect(3.4, 12.0, 4.0, 7.4, 2.0);
            ctx.fill();
            rrect(16.6, 12.0, 4.0, 7.4, 2.0);
            ctx.fill();
        } else if (kind === "earbuds") {
            ctx.beginPath();
            ctx.arc(7.6, 9.2, 3.0, 0, Math.PI * 2);
            ctx.fill();
            rrect(6.5, 11.4, 2.3, 7.2, 1.1);
            ctx.fill();
            ctx.beginPath();
            ctx.arc(16.4, 9.2, 3.0, 0, Math.PI * 2);
            ctx.fill();
            rrect(15.2, 11.4, 2.3, 7.2, 1.1);
            ctx.fill();
        } else if (kind === "mouse") {
            ctx.lineWidth = 1.8;
            rrect(6.5, 3.0, 11, 18, 5.5);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(12, 6.2);
            ctx.lineTo(12, 10.2);
            ctx.lineWidth = 1.8;
            ctx.stroke();
        } else if (kind === "keyboard") {
            ctx.lineWidth = 1.7;
            rrect(2.5, 6.5, 19, 11, 2.0);
            ctx.stroke();
            for (let r = 0; r < 2; ++r) {
                for (let c = 0; c < 5; ++c) {
                    ctx.fillRect(5.2 + c * 3.0, 9.2 + r * 3.0, 1.8, 1.6);
                }
            }
            ctx.fillRect(7.5, 15.0, 9.0, 1.4);
        } else if (kind === "gamepad") {
            ctx.lineWidth = 1.8;
            rrect(3.0, 7.2, 18, 10.5, 5.0);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(8.0, 10.6); ctx.lineTo(8.0, 14.2);
            ctx.moveTo(6.2, 12.4); ctx.lineTo(9.8, 12.4);
            ctx.stroke();
            ctx.beginPath();
            ctx.arc(16.2, 11.5, 1.0, 0, Math.PI * 2);
            ctx.arc(14.6, 13.4, 1.0, 0, Math.PI * 2);
            ctx.fill();
        } else if (kind === "watch") {
            ctx.lineWidth = 1.7;
            rrect(7.2, 6.0, 9.6, 12.0, 3.0);
            ctx.stroke();
            rrect(9.0, 2.5, 6.0, 3.5, 1.0);
            ctx.fill();
            rrect(9.0, 18.0, 6.0, 3.5, 1.0);
            ctx.fill();
        } else if (kind === "speaker") {
            ctx.lineWidth = 1.8;
            rrect(5.5, 3.5, 13, 17, 2.5);
            ctx.stroke();
            ctx.beginPath();
            ctx.arc(12, 8.3, 1.6, 0, Math.PI * 2);
            ctx.stroke();
            ctx.beginPath();
            ctx.arc(12, 14.8, 3.2, 0, Math.PI * 2);
            ctx.stroke();
        } else {
            ctx.lineWidth = 1.8;
            rrect(4, 5.5, 16, 10.5, 1.8);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(2, 18.2);
            ctx.lineTo(22, 18.2);
            ctx.lineWidth = 2.0;
            ctx.stroke();
        }
    }
}
