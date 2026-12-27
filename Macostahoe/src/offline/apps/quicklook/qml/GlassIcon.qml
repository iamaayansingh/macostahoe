import QtQuick

Canvas {
    id: iconCanvas
    property string iconName: "play" // play, pause, back10, fwd10, volume, muted, fullscreen, unfullscreen, loop, open
    property color iconColor: "#ffffff"
    property int iconSize: 18

    implicitWidth: iconSize
    implicitHeight: iconSize
    antialiasing: true

    onIconNameChanged: requestPaint()
    onIconColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const w = width;
        const h = height;
        if (w <= 0 || h <= 0) return;

        ctx.save();
        ctx.scale(w / 24.0, h / 24.0);
        ctx.fillStyle = iconColor.toString();
        ctx.strokeStyle = iconColor.toString();
        ctx.lineCap = "round";
        ctx.lineJoin = "round";

        if (iconName === "play") {
            ctx.beginPath();
            ctx.moveTo(7.5, 5.2);
            ctx.bezierCurveTo(7.5, 4.3, 8.5, 3.8, 9.3, 4.25);
            ctx.lineTo(19.4, 10.95);
            ctx.bezierCurveTo(20.15, 11.45, 20.15, 12.55, 19.4, 13.05);
            ctx.lineTo(9.3, 19.75);
            ctx.bezierCurveTo(8.5, 20.2, 7.5, 19.7, 7.5, 18.8);
            ctx.closePath();
            ctx.fill();
        } else if (iconName === "pause") {
            function roundBar(x, y, bw, bh, r) {
                ctx.beginPath();
                ctx.moveTo(x + r, y);
                ctx.lineTo(x + bw - r, y);
                ctx.arcTo(x + bw, y, x + bw, y + r, r);
                ctx.lineTo(x + bw, y + bh - r);
                ctx.arcTo(x + bw, y + bh, x + bw - r, y + bh, r);
                ctx.lineTo(x + r, y + bh);
                ctx.arcTo(x, y + bh, x, y + bh - r, r);
                ctx.lineTo(x, y + r);
                ctx.arcTo(x, y, x + r, y, r);
                ctx.closePath();
                ctx.fill();
            }
            roundBar(6.2, 4.8, 4.2, 14.4, 1.8);
            roundBar(13.6, 4.8, 4.2, 14.4, 1.8);
        } else if (iconName === "back10" || iconName === "fwd10") {
            const back = iconName === "back10";
            ctx.lineWidth = 2.0;
            ctx.beginPath();
            if (back) {
                ctx.arc(12, 13, 7.2, -Math.PI * 0.5, Math.PI * 1.15, false);
            } else {
                ctx.arc(12, 13, 7.2, -Math.PI * 0.5, -Math.PI * 2.15, true);
            }
            ctx.stroke();
            // Arrow head at top
            ctx.beginPath();
            if (back) {
                ctx.moveTo(12, 3.3);
                ctx.lineTo(8.8, 5.8);
                ctx.lineTo(12, 8.2);
            } else {
                ctx.moveTo(12, 3.3);
                ctx.lineTo(15.2, 5.8);
                ctx.lineTo(12, 8.2);
            }
            ctx.closePath();
            ctx.fill();
            ctx.font = "bold 7.5px sans-serif";
            ctx.textAlign = "center";
            ctx.textBaseline = "middle";
            ctx.fillText("10", 12, 13.4);
        } else if (iconName === "volume" || iconName === "muted") {
            ctx.beginPath();
            ctx.moveTo(4, 9.5);
            ctx.lineTo(7.8, 9.5);
            ctx.lineTo(12.5, 5.3);
            ctx.lineTo(12.5, 18.7);
            ctx.lineTo(7.8, 14.5);
            ctx.lineTo(4, 14.5);
            ctx.closePath();
            ctx.fill();
            ctx.lineWidth = 2.0;
            if (iconName === "volume") {
                ctx.beginPath();
                ctx.arc(13.5, 12, 3.6, -0.75, 0.75, false);
                ctx.stroke();
                ctx.beginPath();
                ctx.arc(13.5, 12, 6.8, -0.82, 0.82, false);
                ctx.stroke();
            } else {
                ctx.beginPath();
                ctx.moveTo(15.5, 9.2);
                ctx.lineTo(20.5, 14.8);
                ctx.moveTo(20.5, 9.2);
                ctx.lineTo(15.5, 14.8);
                ctx.stroke();
            }
        } else if (iconName === "fullscreen") {
            ctx.lineWidth = 2.0;
            ctx.beginPath();
            ctx.moveTo(4.5, 9.5); ctx.lineTo(4.5, 4.5); ctx.lineTo(9.5, 4.5);
            ctx.moveTo(14.5, 4.5); ctx.lineTo(19.5, 4.5); ctx.lineTo(19.5, 9.5);
            ctx.moveTo(19.5, 14.5); ctx.lineTo(19.5, 19.5); ctx.lineTo(14.5, 19.5);
            ctx.moveTo(9.5, 19.5); ctx.lineTo(4.5, 19.5); ctx.lineTo(4.5, 14.5);
            ctx.stroke();
        } else if (iconName === "unfullscreen") {
            ctx.lineWidth = 2.0;
            ctx.beginPath();
            ctx.moveTo(4.5, 9.5); ctx.lineTo(9.5, 9.5); ctx.lineTo(9.5, 4.5);
            ctx.moveTo(14.5, 4.5); ctx.lineTo(14.5, 9.5); ctx.lineTo(19.5, 9.5);
            ctx.moveTo(19.5, 14.5); ctx.lineTo(14.5, 14.5); ctx.lineTo(14.5, 19.5);
            ctx.moveTo(9.5, 19.5); ctx.lineTo(9.5, 14.5); ctx.lineTo(4.5, 14.5);
            ctx.stroke();
        } else if (iconName === "loop") {
            ctx.lineWidth = 2.0;
            ctx.beginPath();
            ctx.moveTo(17, 4.5); ctx.lineTo(20, 7.2); ctx.lineTo(17, 9.9);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(5, 11); ctx.lineTo(5, 9.2);
            ctx.arcTo(5, 7.2, 7, 7.2, 2);
            ctx.lineTo(19.5, 7.2);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(7, 19.5); ctx.lineTo(4, 16.8); ctx.lineTo(7, 14.1);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(19, 13); ctx.lineTo(19, 14.8);
            ctx.arcTo(19, 16.8, 17, 16.8, 2);
            ctx.lineTo(4.5, 16.8);
            ctx.stroke();
        } else if (iconName === "open") {
            ctx.lineWidth = 2.0;
            ctx.beginPath();
            ctx.moveTo(13.5, 5); ctx.lineTo(19, 5); ctx.lineTo(19, 10.5);
            ctx.moveTo(11, 13); ctx.lineTo(18.6, 5.4);
            ctx.moveTo(19, 14.5); ctx.lineTo(19, 17.5);
            ctx.arcTo(19, 19, 17.5, 19, 1.5);
            ctx.lineTo(6.5, 19);
            ctx.arcTo(5, 19, 5, 17.5, 1.5);
            ctx.lineTo(5, 6.5);
            ctx.arcTo(5, 5, 6.5, 5, 1.5);
            ctx.lineTo(9.5, 5);
            ctx.stroke();
        }
        ctx.restore();
    }
}
