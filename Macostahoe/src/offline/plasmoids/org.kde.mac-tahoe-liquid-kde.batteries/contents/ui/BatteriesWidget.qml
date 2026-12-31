// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// Modified by: Aayan Singh (2026-12-21)
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.

// SPDX-License-Identifier: GPL-3.0-or-later
// Shared macOS Tahoe Liquid Glass "Batteries" view for the 3 fixed-size desktop widgets:
//   - "small"  (172×172): 1 device => single ring + big %; 2+ devices => 2×2 rings
//   - "medium" (364×162): 4×1 horizontal rings with % underneath
//   - "large"  (364×356): 6 hairline-divided rows with icon, name, %, and battery capsule
// Always renders in true refractive Liquid Glass (like Control Center), with distinct
// Light Mode (airy frosted milky glass) and Dark Mode (smoked dark glass) styling.
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Support
import "components"

Item {
    id: widget
    // "small" | "medium" | "large"
    property string variant: "medium"

    readonly property int fixedW: variant === "small" ? 168 : 352
    readonly property int fixedH: variant === "small" ? 168 : (variant === "medium" ? 168 : 352)
    readonly property real cardRadius: Math.round(Math.min(width > 0 ? width : fixedW, height > 0 ? height : fixedH) * 0.22)

    implicitWidth: fixedW
    implicitHeight: fixedH

    // Detect system Dark vs Light mode cleanly from theme background luminance.
    readonly property bool systemIsDark: {
        const bg = Kirigami.Theme.backgroundColor;
        const lum = 0.299 * bg.r + 0.587 * bg.g + 0.114 * bg.b;
        return lum < 0.5;
    }

    // Distinct Light vs Dark crystal-clear water-like Liquid Glass palettes (zero frost!).
    readonly property color glassTintColor: systemIsDark ? "#101218" : "#ffffff"
    readonly property real glassTintAlpha: systemIsDark ? 0.24 : 0.06
    readonly property real glassFallbackAlpha: systemIsDark ? 0.36 : 0.14
    readonly property real glassSpecStrength: systemIsDark ? 0.90 : 1.0
    readonly property real glassChromaStrength: systemIsDark ? 0.38 : 0.46
    readonly property color fg: "#ffffff"
    readonly property color trackColor: systemIsDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.30)
    readonly property color dividerColor: systemIsDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.24)

    readonly property alias widgetSurface: glass

    property var devices: []
    property int _pollSeq: 0
    readonly property string _scriptPath: {
        const u = String(Qt.resolvedUrl("battery_devices.py"));
        return u.startsWith("file://") ? decodeURIComponent(u.slice(7)) : u;
    }

    function _shQuote(s: string): string {
        return "'" + String(s || "").replace(/'/g, "'\\''") + "'";
    }

    function accentColorFor(dev): color {
        if (!dev) return "#30d158";
        if (dev.lowPower) return "#ffcc00";
        if (dev.charging || dev.plugged) return "#30d158";
        if (Number(dev.percent) <= 20) return "#ff453a";
        return "#30d158";
    }

    function refreshDevices(): void {
        _pollSeq += 1;
        collector.connectSource("python3 " + _shQuote(_scriptPath) + " # mttkde-bat=" + _pollSeq);
    }

    Support.DataSource {
        id: collector
        engine: "executable"
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName);
            const stdout = (data && data.stdout) ? String(data.stdout).trim() : "";
            if (!stdout || stdout[0] !== "[") return;
            try {
                const parsed = JSON.parse(stdout);
                if (Array.isArray(parsed)) {
                    widget.devices = parsed;
                }
            } catch (e) {}
        }
    }

    readonly property bool activeVisible: widget.visible && (!widget.Window.window || widget.Window.window.visible)
    onActiveVisibleChanged: if (activeVisible) widget.refreshDevices()

    Timer {
        interval: 4000
        repeat: true
        running: widget.activeVisible
        triggeredOnStart: true
        onTriggered: widget.refreshDevices()
    }

    // Crystal-clear water-like Tahoe Liquid Glass (never auto-darkened in Light Mode!).
    LiquidGlass {
        id: glass
        anchors.fill: parent
        allowAutoDarken: false
        radius: widget.cardRadius
        roundness: 5.0
        refractThickness: widget.systemIsDark ? 44 : 48
        refractIOR: widget.systemIsDark ? 1.85 : 1.90
        refractScale: widget.systemIsDark ? 88 : 96
        tint: widget.glassTintColor
        tintAlpha: widget.glassTintAlpha
        chromaStrength: widget.glassChromaStrength
        specStrength: widget.glassSpecStrength
        blurRadius: 0
        blurAlgorithm: 0
        realtimeRefraction: false
        fallbackOpacity: widget.glassFallbackAlpha
        solidMode: false
        solidColor: widget.glassTintColor
    }

    // Reusable circular ring gauge
    component BatteryRing: Item {
        id: ring
        property var device: null
        property bool showPercent: false
        property real diameter: Math.min(width, showPercent ? height * 0.72 : height)
        readonly property bool occupied: !!device
        readonly property real pct: occupied ? Math.max(0, Math.min(100, Number(device.percent) || 0)) : 0
        readonly property color arcColor: widget.accentColorFor(device)
        readonly property real strokeWidth: Math.max(5.5, Math.round(diameter * 0.105))

        Item {
            width: ring.diameter
            height: ring.diameter
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: ring.showPercent ? parent.top : undefined
            anchors.verticalCenter: ring.showPercent ? undefined : parent.verticalCenter

            Canvas {
                anchors.fill: parent
                antialiasing: true
                property real animatedPct: ring.pct
                Behavior on animatedPct { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                property color arcColor: ring.arcColor
                property color trackColor: widget.trackColor
                property bool occupied: ring.occupied
                onAnimatedPctChanged: requestPaint()
                onArcColorChanged: requestPaint()
                onTrackColorChanged: requestPaint()
                onOccupiedChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    ctx.clearRect(0, 0, width, height);
                    const cx = width / 2;
                    const cy = height / 2;
                    const r = Math.min(width, height) / 2 - ring.strokeWidth / 2 - 1;
                    if (r <= 2) return;

                    ctx.beginPath();
                    ctx.arc(cx, cy, r, 0, Math.PI * 2);
                    ctx.strokeStyle = trackColor;
                    ctx.lineWidth = ring.strokeWidth;
                    ctx.stroke();

                    if (occupied && animatedPct > 0) {
                        ctx.beginPath();
                        ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * (animatedPct / 100), false);
                        ctx.strokeStyle = arcColor;
                        ctx.lineWidth = ring.strokeWidth;
                        ctx.lineCap = "round";
                        ctx.stroke();
                    }
                }
            }

            DeviceIcon {
                visible: ring.occupied
                anchors.centerIn: parent
                width: Math.round(ring.diameter * 0.54)
                height: width
                kind: ring.occupied ? (ring.device.kind || "laptop") : "laptop"
                color: widget.fg
            }

            Shape {
                visible: ring.occupied && Boolean(ring.device.charging)
                anchors.horizontalCenter: parent.horizontalCenter
                y: -3
                width: 8
                height: 12
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: widget.fg
                    startX: 4.5; startY: 0
                    PathLine { x: 0.4; y: 6.2 }
                    PathLine { x: 3.1; y: 6.2 }
                    PathLine { x: 2.4; y: 11.0 }
                    PathLine { x: 6.6; y: 4.8 }
                    PathLine { x: 3.9; y: 4.8 }
                    PathLine { x: 4.5; y: 0 }
                }
            }
        }

        Text {
            visible: ring.showPercent && ring.occupied
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            text: Math.round(ring.pct) + "%"
            color: widget.fg
            font.family: "SF Pro Display"
            font.pixelSize: 21
            font.weight: Font.Normal
        }

        PlasmaCore.ToolTipArea {
            anchors.fill: parent
            active: ring.occupied
            mainText: ring.occupied ? (ring.device.name + " — " + Math.round(ring.pct) + "%") : ""
            subText: ring.occupied
                ? (ring.device.charging ? i18n("Charging")
                    : ring.device.plugged ? i18n("Plugged In")
                    : ring.device.lowPower ? i18n("Low Power Mode")
                    : ring.device.source === "adb" ? i18n("Connected via ADB")
                    : ring.device.source === "kdeconnect" ? i18n("KDE Connect")
                    : i18n("On Battery"))
                : ""
        }
    }

    // Small list battery capsule (right side of Large list rows).
    component ListBatteryCapsule: Item {
        id: cap
        property real percent: 0
        property color fillColor: "#30d158"
        implicitWidth: 28
        implicitHeight: 13
        readonly property real level: Math.max(0, Math.min(100, Number(percent) || 0))

        Rectangle {
            id: capBody
            width: 24; height: 12; radius: 3.5
            anchors.verticalCenter: parent.verticalCenter
            color: "transparent"
            border.width: 1.25
            border.color: Qt.rgba(1, 1, 1, widget.systemIsDark ? 0.50 : 0.72)
            Rectangle {
                x: 2; y: 2
                height: 8; radius: 1.6
                color: cap.fillColor
                width: cap.level <= 0 ? 0 : Math.max(2.5, 20 * (cap.level / 100))
                Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            }
        }
        Rectangle {
            x: 25.5
            anchors.verticalCenter: parent.verticalCenter
            width: 1.5; height: 4.5; radius: 0.75
            color: Qt.rgba(1, 1, 1, widget.systemIsDark ? 0.50 : 0.72)
        }
    }

    // ── VARIANT 1A: Small (single device: big ring top-left + big % bottom-left) ──
    Item {
        visible: widget.variant === "small" && widget.devices.length <= 1
        anchors.fill: parent
        anchors.margins: Math.round(Math.min(widget.width, widget.height) * 0.085)

        BatteryRing {
            readonly property real ringD: Math.round(Math.min(parent.width, parent.height) * 0.56)
            x: 0; y: 0
            width: ringD; height: ringD
            diameter: ringD
            device: widget.devices.length > 0 ? widget.devices[0] : null
            showPercent: false
        }

        Text {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -2
            text: widget.devices.length > 0 ? (Math.round(Number(widget.devices[0].percent) || 0) + "%") : "—"
            color: widget.fg
            font.family: "SF Pro Display"
            font.pixelSize: Math.round(Math.min(widget.width, widget.height) * 0.24)
            font.weight: Font.Normal
            font.letterSpacing: -1.0
        }
    }

    // ── VARIANT 1B: Small (2+ devices: 2×2 circular rings) ────────────────────────
    Grid {
        visible: widget.variant === "small" && widget.devices.length > 1
        anchors.centerIn: parent
        columns: 2
        rowSpacing: 8
        columnSpacing: 8
        readonly property real ringD: Math.max(48, Math.floor((Math.min(widget.width, widget.height) - 34) / 2))

        Repeater {
            model: 4
            delegate: BatteryRing {
                required property int index
                width: parent.ringD; height: parent.ringD
                diameter: parent.ringD
                device: index < widget.devices.length ? widget.devices[index] : null
                showPercent: false
            }
        }
    }

    // ── VARIANT 2: Medium (4×1 horizontal rings with % underneath) ────────────────
    Row {
        visible: widget.variant === "medium"
        anchors.centerIn: parent
        spacing: 10
        readonly property real slotW: Math.max(60, Math.floor((widget.width - 28 - 30) / 4))
        readonly property real ringD: Math.min(72, slotW)

        Repeater {
            model: 4
            delegate: BatteryRing {
                required property int index
                width: parent.slotW; height: Math.min(116, widget.height - 28)
                diameter: parent.ringD
                device: index < widget.devices.length ? widget.devices[index] : null
                showPercent: true
            }
        }
    }

    // ── VARIANT 3: Large (6 hairline-divided rows) ────────────────────────────────
    Column {
        visible: widget.variant === "large"
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 10
        anchors.bottomMargin: 10
        readonly property real rowH: Math.max(42, Math.floor(height / 6))

        Repeater {
            model: 6
            delegate: Item {
                required property int index
                readonly property var dev: index < widget.devices.length ? widget.devices[index] : null
                width: parent.width
                height: parent.rowH

                RowLayout {
                    visible: !!dev
                    anchors.fill: parent
                    spacing: 14

                    DeviceIcon {
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        kind: dev ? (dev.kind || "laptop") : "laptop"
                        color: widget.fg
                    }

                    Text {
                        Layout.fillWidth: true
                        text: dev ? (dev.name + (dev.charging ? " ⚡" : "")) : ""
                        color: widget.fg
                        font.family: "SF Pro Display"
                        font.pixelSize: 16
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }

                    Text {
                        text: dev ? (Math.round(Number(dev.percent) || 0) + "%") : ""
                        color: widget.fg
                        font.family: "SF Pro Display"
                        font.pixelSize: 15
                        font.weight: Font.Normal
                    }

                    ListBatteryCapsule {
                        percent: dev ? Number(dev.percent) || 0 : 0
                        fillColor: widget.accentColorFor(dev)
                    }
                }

                Rectangle {
                    visible: index < 5
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: widget.dividerColor
                }
            }
        }
    }
}
