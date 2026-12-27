import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: clockRoot
    spacing: Math.round(2 * uiScale)

    property date currentDateTime: new Date()
    property real uiScale: 1.0
    property int timeFontStyle: 0
    property color timeColor: "#ffffff"
    property color explicitTimeColor: "#ffffff"
    property string timeColorRaw: "auto"
    property int timeFrost: 15
    property real contentOpacity: 1.0
    property real dateOpacity: contentOpacity
    property real timeOpacity: contentOpacity
    property bool alwaysShowClock: true
    property bool useSharedConfig: true
    property bool ownTimer: true

    Loader {
        id: sharedCfgLoader
        active: clockRoot.useSharedConfig
        asynchronous: false
        source: clockRoot.useSharedConfig ? "file:///var/lib/sddm-wallpaper/ClockConfig.qml" : ""
        onLoaded: {
            if (!clockRoot.useSharedConfig || !item) return;
            clockRoot.timeFontStyle = item.timeFontStyle;
            clockRoot.timeColorRaw = String(item.timeColor || "auto");
            if (clockRoot.timeColorRaw.toLowerCase() !== "auto") {
                clockRoot.explicitTimeColor = clockRoot.timeColorRaw;
            }
            clockRoot.timeFrost = item.timeFrost;
            clockRoot.alwaysShowClock = item.alwaysShowClock;
        }
    }

    Timer {
        interval: 1000
        running: clockRoot.ownTimer
        repeat: true
        triggeredOnStart: true
        onTriggered: clockRoot.currentDateTime = new Date()
    }

    FontLoader { id: fontDefault; source: "../fonts/SFUIText-Semibold.otf" }
    FontLoader { id: fontRounded; source: "../fonts/ios_rounded.otf" }
    FontLoader { id: fontSoft;    source: "../fonts/ios_default_sbold_soft.otf" }
    FontLoader { id: fontRails;   source: "../fonts/ios_rails.otf" }
    FontLoader { id: fontSerif;   source: "../fonts/ios_newyork.otf" }
    FontLoader { id: fontStencil; source: "../fonts/ios_stencil.otf" }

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

    Label {
        text: Qt.formatDateTime(clockRoot.currentDateTime, "dddd, MMMM d")
        color: clockRoot.timeColor
        opacity: clockRoot.dateOpacity
        style: clockRoot.softwareRendering ? Text.Outline : Text.Normal
        styleColor: clockRoot.softwareRendering ? Kirigami.Theme.backgroundColor : "transparent"
        font.pixelSize: Math.round(26 * clockRoot.uiScale)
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
        text: Qt.formatDateTime(clockRoot.currentDateTime, "h:mm AP")
        color: clockRoot.timeColor
        opacity: clockRoot.timeOpacity
        style: clockRoot.softwareRendering ? Text.Outline : Text.Normal
        styleColor: clockRoot.softwareRendering ? Kirigami.Theme.backgroundColor : "transparent"
        font.pixelSize: Math.round(117 * clockRoot.uiScale)
        font.bold: clockRoot.timeFontStyle === 0 || clockRoot.timeFontStyle === 1
        Layout.alignment: Qt.AlignHCenter
        font.family: clockRoot.selectedTimeFont
    }
}
