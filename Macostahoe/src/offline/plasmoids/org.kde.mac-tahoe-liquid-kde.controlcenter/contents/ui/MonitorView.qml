// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// Modified by: Aayan Singh (2026-12-21)
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.

// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "ControlStyle.js" as Style

Item {
    id: root
    property string mode: "monitor" // "monitor" | "cpu" | "ram"
    property string tileSize: "medium"
    property int cpuPercent: 0
    property real ramUsedGb: 0
    property real ramTotalGb: 0
    property int ramPercent: 0
    readonly property string ramText: ramTotalGb > 0
        ? ramUsedGb.toFixed(1) + "/" + ramTotalGb.toFixed(1) + " GB"
        : "—/— GB"
    readonly property bool isSmall: tileSize === "small"
    readonly property bool isWide: tileSize === "wide"
    readonly property bool isLarge: tileSize === "large"
    readonly property color fg: Style.foreground(root, Window.window, Kirigami.Theme.textColor)
    readonly property color muted: Qt.rgba(fg.r, fg.g, fg.b, 0.72)
    readonly property color trackColor: Qt.rgba(fg.r, fg.g, fg.b, 0.18)
    readonly property color cpuColor: cpuPercent >= 85 ? "#ff3b30" : (cpuPercent >= 65 ? "#ff9500" : "#30d158")
    readonly property color ramColor: ramPercent >= 85 ? "#ff3b30" : (ramPercent >= 70 ? "#ff9500" : "#0a84ff")

    signal clicked()
    signal rightClicked()

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) root.rightClicked();
            else root.clicked();
        }
    }

    // Small single-circle compact readout (for CPU, RAM, or Monitor in 1x1 cell).
    ColumnLayout {
        visible: root.isSmall
        anchors.centerIn: parent
        spacing: 2
        Kirigami.Icon {
            Layout.alignment: Qt.AlignHCenter
            width: 18
            height: 18
            source: Style.symbol("mac-speedometer")
            isMask: true
            color: root.mode === "ram" ? root.ramColor : root.cpuColor
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.mode === "ram" ? (root.ramPercent + "%") : (root.cpuPercent + "%")
            color: root.fg
            font.family: Style.family
            font.pixelSize: 11
            font.weight: Font.DemiBold
        }
    }

    // Wide horizontal dual-gauge layout (CPU % | RAM used/total).
    RowLayout {
        visible: root.isWide
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 14

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: i18n("CPU")
                    color: root.muted
                    font.family: Style.family
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.cpuPercent + "%"
                    color: root.fg
                    font.family: Style.family
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 6
                radius: 3
                color: root.trackColor
                Rectangle {
                    width: parent.width * Math.max(0.03, root.cpuPercent / 100)
                    height: parent.height
                    radius: 3
                    color: root.cpuColor
                    Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: i18n("RAM")
                    color: root.muted
                    font.family: Style.family
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.ramText
                    color: root.fg
                    font.family: Style.family
                    font.pixelSize: 11
                    font.weight: Font.Bold
                }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 6
                radius: 3
                color: root.trackColor
                Rectangle {
                    width: parent.width * Math.max(0.03, root.ramPercent / 100)
                    height: parent.height
                    radius: 3
                    color: root.ramColor
                    Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                }
            }
        }
    }

    // Medium (2x1) and Large (2x2) stacked CPU % + RAM used/total card.
    ColumnLayout {
        visible: !root.isSmall && !root.isWide
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: root.isLarge ? 12 : 8
        anchors.bottomMargin: root.isLarge ? 12 : 8
        spacing: root.isLarge ? 10 : 5

        RowLayout {
            visible: root.isLarge
            Layout.fillWidth: true
            spacing: 7
            Kirigami.Icon {
                width: 18
                height: 18
                source: Style.symbol("mac-speedometer")
                isMask: true
                color: root.fg
            }
            Text {
                text: root.mode === "cpu" ? i18n("CPU Monitor") : (root.mode === "ram" ? i18n("RAM Monitor") : i18n("System Monitor"))
                color: root.fg
                font.family: Style.family
                font.pixelSize: Style.tileTitle
                font.weight: Font.DemiBold
            }
        }

        ColumnLayout {
            visible: root.mode !== "ram"
            Layout.fillWidth: true
            spacing: 2
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: i18n("CPU")
                    color: root.muted
                    font.family: Style.family
                    font.pixelSize: root.isLarge ? 12 : 10.5
                    font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.cpuPercent + "%"
                    color: root.fg
                    font.family: Style.family
                    font.pixelSize: root.isLarge ? 13 : 11
                    font.weight: Font.Bold
                }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: root.isLarge ? 7 : 4
                radius: height / 2
                color: root.trackColor
                Rectangle {
                    width: parent.width * Math.max(0.03, root.cpuPercent / 100)
                    height: parent.height
                    radius: height / 2
                    color: root.cpuColor
                    Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                }
            }
        }

        ColumnLayout {
            visible: root.mode !== "cpu"
            Layout.fillWidth: true
            spacing: 2
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: i18n("RAM")
                    color: root.muted
                    font.family: Style.family
                    font.pixelSize: root.isLarge ? 12 : 10.5
                    font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.ramText
                    color: root.fg
                    font.family: Style.family
                    font.pixelSize: root.isLarge ? 11.5 : 10
                    font.weight: Font.Bold
                }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: root.isLarge ? 7 : 4
                radius: height / 2
                color: root.trackColor
                Rectangle {
                    width: parent.width * Math.max(0.03, root.ramPercent / 100)
                    height: parent.height
                    radius: height / 2
                    color: root.ramColor
                    Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                }
            }
        }

        Text {
            visible: root.isLarge
            Layout.fillWidth: true
            text: i18n("Memory in use: %1%", root.ramPercent)
            color: root.muted
            font.family: Style.family
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }
}
