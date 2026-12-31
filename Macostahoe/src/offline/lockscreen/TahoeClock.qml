import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: clockRoot
    spacing: Math.round(-4 * uiScale)

    property date currentDateTime: new Date()
    property bool ownTimer: false
    property real uiScale: 1.0
    property int timeFontStyle: 0
    property string timeFormat: "tahoe"
    property color timeColor: "#ffffff"
    property real contentOpacity: 1.0
    property real dateOpacity: contentOpacity
    property real timeOpacity: contentOpacity

    Timer {
        interval: 1000
        running: clockRoot.ownTimer
        repeat: true
        triggeredOnStart: true
        onTriggered: clockRoot.currentDateTime = new Date()
    }

    FontLoader { id: fontDefault; source: "fonts/SFUIText-Semibold.otf" }
    FontLoader { id: fontRounded; source: "fonts/ios_rounded.otf" }
    FontLoader { id: fontSoft;    source: "fonts/ios_default_sbold_soft.otf" }
    FontLoader { id: fontRails;   source: "fonts/ios_rails.otf" }
    FontLoader { id: fontSerif;   source: "fonts/ios_newyork.otf" }
    FontLoader { id: fontStencil; source: "fonts/ios_stencil.otf" }

    readonly property var _timeFonts: [
        fontDefault.name,
        fontRounded.name,
        fontSoft.name,
        fontRails.name,
        fontSerif.name,
        fontStencil.name
    ]
    readonly property string selectedTimeFont: {
        const idx = clockRoot.timeFontStyle;
        return (idx >= 0 && idx < _timeFonts.length && _timeFonts[idx]) ? _timeFonts[idx] : fontDefault.name;
    }

    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software
    readonly property bool isLightTint: (timeColor.r * 0.299 + timeColor.g * 0.587 + timeColor.b * 0.114) > 0.45

    // Date keeps the clean default font style, and matches the chosen color.
    Label {
        text: Qt.formatDateTime(clockRoot.currentDateTime, "dddd, MMMM d")
        color: clockRoot.timeColor
        opacity: clockRoot.dateOpacity
        style: clockRoot.softwareRendering ? Text.Outline : Text.Normal
        styleColor: clockRoot.softwareRendering ? Kirigami.Theme.backgroundColor : "transparent"
        font.pixelSize: Math.round(23 * clockRoot.uiScale)
        font.weight: Font.DemiBold
        font.capitalization: Font.Capitalize
        Layout.alignment: Qt.AlignHCenter
        font.family: fontDefault.name
        layer.enabled: !clockRoot.softwareRendering && clockRoot.dateOpacity > 0.01
        layer.effect: DropShadow {
            horizontalOffset: 0
            verticalOffset: 1
            radius: Math.max(2, Math.round(6 * clockRoot.uiScale))
            samples: 13
            color: clockRoot.isLightTint ? "#45000000" : "#35ffffff"
        }
    }

    Label {
        text: Qt.formatDateTime(
            clockRoot.currentDateTime,
            clockRoot.timeFormat === "24h" ? "HH:mm" : (clockRoot.timeFormat === "12h" ? "h:mm AP" : "h:mm")
        )
        color: clockRoot.timeColor
        opacity: clockRoot.timeOpacity
        style: clockRoot.softwareRendering ? Text.Outline : Text.Normal
        styleColor: clockRoot.softwareRendering ? Kirigami.Theme.backgroundColor : "transparent"
        font.pixelSize: Math.round(120 * clockRoot.uiScale)
        font.weight: Font.DemiBold
        Layout.alignment: Qt.AlignHCenter
        font.family: clockRoot.selectedTimeFont
    }
}
