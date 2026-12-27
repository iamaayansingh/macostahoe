// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// Modified by: Aayan Singh (2026-12-21)
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.

// SPDX-License-Identifier: GPL-3.0-or-later
// macOS Tahoe Liquid Glass "Batteries" desktop widget.
// Supports all 3 layouts automatically as you resize on the desktop:
//   - Small  (2×2 circular rings)
//   - Medium (4×1 circular rings with % underneath)
//   - Large  (List view with icon, name, %, and filled battery capsule)
// Detects laptop battery, ADB-connected phones, KDE Connect devices, and UPower/Bluetooth peripherals.
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Support
import org.kde.mac.tahoe.launcher as NativeInk
import "components"
import "../../../org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui" as Settings

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    Settings.SettingsEntry { id: settingsEntry; widgetId: Plasmoid.id; section: "desktop_widget" }
    PlasmaCore.Action {
        id: refreshAction
        text: i18n("Refresh Batteries")
        icon.name: "view-refresh"
        onTriggered: root.refreshDevices()
    }
    Plasmoid.hasConfigurationInterface: !settingsEntry.available
    Plasmoid.contextualActions: [refreshAction, settingsEntry]

    preferredRepresentation: fullRepresentation

    MacOSColors {
        id: colors
        widgetSurface: root.fullRepresentationItem?.widgetSurface ?? null
        appearance: 2
    }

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
                    root.devices = parsed;
                }
            } catch (e) {}
        }
    }

    Timer {
        interval: 4000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refreshDevices()
    }

    // Circular ring gauge component used by both Small (2×2) and Medium (4×1) layouts.
    component BatteryRing: Item {
        id: ring
        property var device: null
        property bool showPercent: false
        property color fgColor: "#ffffff"
        readonly property bool occupied: !!device
        readonly property real pct: occupied ? Math.max(0, Math.min(100, Number(device.percent) || 0)) : 0
        readonly property color arcColor: root.accentColorFor(device)
        readonly property real ringDiameter: showPercent ? Math.min(width, height * 0.72) : Math.min(width, height)
        readonly property real strokeWidth: Math.max(4, Math.round(ringDiameter * 0.095))

        Item {
            id: ringBox
            width: ring.ringDiameter
            height: ring.ringDiameter
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: ring.showPercent ? parent.top : undefined
            anchors.verticalCenter: ring.showPercent ? undefined : parent.verticalCenter

            Canvas {
                id: ringCanvas
                anchors.fill: parent
                antialiasing: true
                property real animatedPct: ring.pct
                Behavior on animatedPct { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                onAnimatedPctChanged: requestPaint()
                onArcColorChanged: requestPaint()
                onFgColorChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                property color arcColor: ring.arcColor
                property color fgColor: ring.fgColor
                property bool occupied: ring.occupied
                onOccupiedChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    const w = width;
                    const h = height;
                    ctx.reset();
                    ctx.clearRect(0, 0, w, h);
                    const cx = w / 2;
                    const cy = h / 2;
                    const r = Math.min(w, h) / 2 - ring.strokeWidth / 2 - 1;
                    if (r <= 2) return;

                    // Translucent track ring
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, 0, Math.PI * 2);
                    ctx.strokeStyle = Qt.rgba(ring.fgColor.r, ring.fgColor.g, ring.fgColor.b, ring.occupied ? 0.20 : 0.14);
                    ctx.lineWidth = ring.strokeWidth;
                    ctx.stroke();

                    // Active charge arc
                    if (ring.occupied && animatedPct > 0) {
                        const start = -Math.PI / 2;
                        const end = start + (Math.PI * 2) * (animatedPct / 100);
                        ctx.beginPath();
                        ctx.arc(cx, cy, r, start, end, false);
                        ctx.strokeStyle = ring.arcColor;
                        ctx.lineWidth = ring.strokeWidth;
                        ctx.lineCap = "round";
                        ctx.stroke();
                    }
                }
            }

            DeviceIcon {
                visible: ring.occupied
                anchors.centerIn: parent
                width: Math.round(ring.ringDiameter * 0.44)
                height: width
                kind: ring.occupied ? (ring.device.kind || "laptop") : "laptop"
                color: ring.fgColor
            }

            // Tiny charging bolt at top of ring when actively charging
            Shape {
                visible: ring.occupied && Boolean(ring.device.charging)
                anchors.horizontalCenter: parent.horizontalCenter
                y: -1
                width: 7
                height: 11
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: ring.fgColor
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
            color: ring.fgColor
            font.family: "SF Pro Display"
            font.pixelSize: Math.max(12, Math.round(ring.height * 0.21))
            font.weight: Font.Medium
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

    // Compact filled battery capsule used in the Large list layout.
    component ListBatteryCapsule: Item {
        id: cap
        property real percent: 0
        property color fillColor: "#30d158"
        property color ink: "#ffffff"
        implicitWidth: 28
        implicitHeight: 13
        readonly property real level: Math.max(0, Math.min(100, Number(percent) || 0))

        Rectangle {
            id: capBody
            width: 24
            height: 12
            radius: 3.5
            anchors.verticalCenter: parent.verticalCenter
            color: "transparent"
            border.width: 1.25
            border.color: Qt.rgba(cap.ink.r, cap.ink.g, cap.ink.b, 0.55)
            Rectangle {
                x: 2; y: 2
                height: capBody.height - 4
                radius: 1.6
                color: cap.fillColor
                width: cap.level <= 0 ? 0 : Math.max(2.5, (capBody.width - 4) * (cap.level / 100))
                Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            }
        }
        Rectangle {
            x: capBody.width + 1.5
            anchors.verticalCenter: parent.verticalCenter
            width: 1.5
            height: 4.5
            radius: 0.75
            color: Qt.rgba(cap.ink.r, cap.ink.g, cap.ink.b, 0.55)
        }
    }

    fullRepresentation: Item {
        id: full
        readonly property alias widgetSurface: glass
        readonly property color fg: colors.adaptive ? colors.foreground : "#f5f5f7"
        readonly property bool isWide: width >= height * 1.45
        readonly property bool isLarge: !isWide && height >= 260
        readonly property real pad: Math.max(14, Math.round(Math.min(width, height) * 0.08))

        Layout.preferredWidth: 340
        Layout.preferredHeight: 170
        Layout.minimumWidth: 160
        Layout.minimumHeight: 140

        StyleFade { styleColors: colors }

        LiquidGlass {
            id: glass
            anchors.fill: parent
            radius: Math.min(44, Math.round(Math.min(full.width, full.height) * 0.22))
            roundness: 75 / 10
            refractThickness: 35
            refractIOR: 170 / 100
            refractScale: 65
            tint: colors.glassTint
            tintAlpha: 10 / 100
            chromaStrength: 30 / 100
            specStrength: 70 / 100
            blurRadius: contrastSettings.applicationBlurStrength
            blurAlgorithm: 0
            realtimeRefraction: false
            fallbackOpacity: colors.glassFallbackOpacity
            solidMode: colors.isSolid
            solidColor: colors.solidBackground
        }

        // ── Layout 1: Small 2×2 Circular Rings ─────────────────────────────
        GridLayout {
            visible: !full.isWide && !full.isLarge
            anchors.fill: parent
            anchors.margins: full.pad
            columns: 2
            rows: 2
            rowSpacing: Math.max(8, Math.round(full.pad * 0.65))
            columnSpacing: rowSpacing

            Repeater {
                model: 4
                delegate: BatteryRing {
                    required property int index
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    device: index < root.devices.length ? root.devices[index] : null
                    showPercent: false
                    fgColor: full.fg
                }
            }
        }

        // ── Layout 2: Medium 4×1 Circular Rings with % underneath ──────────
        RowLayout {
            visible: full.isWide
            anchors.fill: parent
            anchors.leftMargin: full.pad * 1.1
            anchors.rightMargin: full.pad * 1.1
            anchors.topMargin: full.pad * 0.9
            anchors.bottomMargin: full.pad * 0.75
            spacing: Math.max(10, Math.round(full.pad * 0.75))

            Repeater {
                model: 4
                delegate: BatteryRing {
                    required property int index
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    device: index < root.devices.length ? root.devices[index] : null
                    showPercent: true
                    fgColor: full.fg
                }
            }
        }

        // ── Layout 3: Large List View (matching macOS Batteries card) ──────
        ColumnLayout {
            visible: full.isLarge
            anchors.fill: parent
            anchors.leftMargin: Math.max(16, full.pad)
            anchors.rightMargin: Math.max(16, full.pad)
            anchors.topMargin: 10
            anchors.bottomMargin: 10
            spacing: 0

            Repeater {
                model: Math.max(6, root.devices.length)
                delegate: Item {
                    required property int index
                    readonly property var dev: index < root.devices.length ? root.devices[index] : null
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    RowLayout {
                        visible: !!dev
                        anchors.fill: parent
                        spacing: 12

                        DeviceIcon {
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            kind: dev ? (dev.kind || "laptop") : "laptop"
                            color: full.fg
                        }

                        Text {
                            Layout.fillWidth: true
                            text: dev ? (dev.name + (dev.charging ? " ⚡" : "")) : ""
                            color: full.fg
                            font.family: "SF Pro Display"
                            font.pixelSize: 15
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        Text {
                            text: dev ? (Math.round(Number(dev.percent) || 0) + "%") : ""
                            color: full.fg
                            font.family: "SF Pro Display"
                            font.pixelSize: 15
                            font.weight: Font.Normal
                        }

                        ListBatteryCapsule {
                            percent: dev ? Number(dev.percent) || 0 : 0
                            fillColor: root.accentColorFor(dev)
                            ink: full.fg
                        }
                    }

                    Rectangle {
                        visible: index < Math.max(6, root.devices.length) - 1
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Qt.rgba(full.fg.r, full.fg.g, full.fg.b, 0.14)
                    }
                }
            }
        }
    }
}
