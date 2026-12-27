import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as QtDialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

Kirigami.FormLayout {
    id: configForm

    // TODO Plasma 7: Make this an enum.
    property bool cfg_alwaysShowClock
    property bool cfg_hideClockWhenIdle
    property bool cfg_alwaysShowClockDefault: true
    property bool cfg_hideClockWhenIdleDefault: false

    property alias cfg_showMediaControls: showMediaControls.checked
    property bool cfg_showMediaControlsDefault: false

    property int cfg_timeFontStyle: 0
    property int cfg_timeFontStyleDefault: 0
    property string cfg_timeColor: "#ffffff"
    property string cfg_timeColorDefault: "#ffffff"
    property int cfg_timeFrost: 15
    property int cfg_timeFrostDefault: 15

    twinFormLayouts: parentLayout

    FontLoader { id: styleFont0; source: Qt.resolvedUrl("fonts/SFUIText-Semibold.otf") }
    FontLoader { id: styleFont1; source: Qt.resolvedUrl("fonts/ios_rounded.otf") }
    FontLoader { id: styleFont2; source: Qt.resolvedUrl("fonts/ios_default_sbold_soft.otf") }
    FontLoader { id: styleFont3; source: Qt.resolvedUrl("fonts/ios_rails.otf") }
    FontLoader { id: styleFont4; source: Qt.resolvedUrl("fonts/ios_newyork.otf") }
    FontLoader { id: styleFont5; source: Qt.resolvedUrl("fonts/ios_stencil.otf") }

    readonly property var styleNames: [
        styleFont0.name,
        styleFont1.name,
        styleFont2.name,
        styleFont3.name,
        styleFont4.name,
        styleFont5.name
    ]
    readonly property var styleLabels: ["Classic", "Rounded", "Soft", "Rails", "Serif", "Stencil"]
    readonly property var presetColors: [
        "#ffffff",
        "#dbeafe",
        "#93c5fd",
        "#a7f3d0",
        "#fde68a",
        "#fed7aa",
        "#fbcfe8",
        "#cbd5e1",
        "#111827"
    ]

    QQC2.RadioButton {
        Kirigami.FormData.label: i18ndc("plasma_shell_org.kde.plasma.desktop",
                                        "@title: group",
                                        "Show clock:")
        text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@option:radio Clock always shown", "Always")
        Accessible.name: i18nc("@option:radio", "Always show clock")
        checked: configForm.cfg_alwaysShowClock && !configForm.cfg_hideClockWhenIdle
        onToggled: {
            configForm.cfg_alwaysShowClock = true;
            configForm.cfg_hideClockWhenIdle = false;
        }

        KCM.SettingHighlighter {
            id: clockAlwaysHighlighter
            highlight: configForm.cfg_alwaysShowClock != configForm.cfg_alwaysShowClockDefault
                || configForm.cfg_hideClockWhenIdle != configForm.cfg_hideClockWhenIdleDefault
        }
    }

    QQC2.RadioButton {
        text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@option:radio Clock shown only while unlock prompt is visible", "On unlocking prompt")
        Accessible.name: i18nc("@option:radio", "Show clock only on unlocking prompt")
        checked: configForm.cfg_alwaysShowClock && configForm.cfg_hideClockWhenIdle
        onToggled: {
            configForm.cfg_alwaysShowClock = true;
            configForm.cfg_hideClockWhenIdle = true;
        }

        KCM.SettingHighlighter {
            highlight: clockAlwaysHighlighter.highlight
        }
    }

    QQC2.RadioButton {
        text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@option:radio Clock never shown", "Never")
        Accessible.name: i18nc("@option:radio", "Never show clock")
        checked: !configForm.cfg_alwaysShowClock
        onToggled: {
            configForm.cfg_alwaysShowClock = false;
        }

        KCM.SettingHighlighter {
            highlight: clockAlwaysHighlighter.highlight
        }
    }

    QQC2.CheckBox {
        id: showMediaControls
        Kirigami.FormData.label: i18ndc("plasma_shell_org.kde.plasma.desktop",
                                        "@title: group UI controls for playback of multimedia content",
                                        "Media controls:")
        text: i18ndc("plasma_shell_org.kde.plasma.desktop",
                     "@option:check",
                     "Show under unlocking prompt")

        KCM.SettingHighlighter {
            highlight: configForm.cfg_showMediaControlsDefault != configForm.cfg_showMediaControls
        }
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18n("Time Style (Login & Lock Screen)")
    }

    // 6-card visual "12" font picker (time only, date remains default)
    GridLayout {
        id: timeStyleGrid
        Kirigami.FormData.label: i18n("Time font style:")
        columns: 3
        columnSpacing: 10
        rowSpacing: 10

        Repeater {
            model: 6
            delegate: Rectangle {
                id: styleCard
                required property int index
                readonly property bool selected: configForm.cfg_timeFontStyle === index
                implicitWidth: 96
                implicitHeight: 68
                radius: 14
                color: selected
                    ? Qt.rgba(0.28, 0.45, 0.65, 0.55)
                    : (cardMouse.containsMouse ? Qt.rgba(0.22, 0.35, 0.52, 0.35) : Qt.rgba(0.16, 0.25, 0.38, 0.28))
                border.width: selected ? 2 : 1
                border.color: selected ? Qt.rgba(1, 1, 1, 0.72) : Qt.rgba(1, 1, 1, 0.18)

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 2

                    QQC2.Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: "12"
                        color: (configForm.cfg_timeColor && configForm.cfg_timeColor.toLowerCase() !== "auto") ? configForm.cfg_timeColor : "#ffffff"
                        opacity: 0.45 + 0.50 * (configForm.cfg_timeFrost / 100.0)
                        font.family: configForm.styleNames[styleCard.index] || ""
                        font.pixelSize: 30
                        font.bold: styleCard.index === 0 || styleCard.index === 1
                    }

                    QQC2.Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: configForm.styleLabels[styleCard.index]
                        color: selected ? "#ffffff" : Kirigami.Theme.disabledTextColor
                        font.pixelSize: 10
                    }
                }

                MouseArea {
                    id: cardMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: configForm.cfg_timeFontStyle = styleCard.index
                }
            }
        }
    }

    KCM.SettingHighlighter {
        target: timeStyleGrid
        highlight: configForm.cfg_timeFontStyle !== configForm.cfg_timeFontStyleDefault
    }

    RowLayout {
        id: timeFrostRow
        Kirigami.FormData.label: i18n("Liquid glass:")
        spacing: 8

        QQC2.Label {
            text: i18n("Liquid")
            opacity: 0.78
            font.pixelSize: 11
        }

        QQC2.Slider {
            id: frostSlider
            from: 0
            to: 100
            stepSize: 5
            value: configForm.cfg_timeFrost
            onMoved: configForm.cfg_timeFrost = Math.round(value)
            Layout.preferredWidth: 160
        }

        QQC2.Label {
            text: i18n("Frosted")
            opacity: 0.78
            font.pixelSize: 11
        }
    }

    KCM.SettingHighlighter {
        target: timeFrostRow
        highlight: configForm.cfg_timeFrost !== configForm.cfg_timeFrostDefault
    }

    RowLayout {
        id: timeColorRow
        Kirigami.FormData.label: i18n("Time color:")
        spacing: 8

        Rectangle {
            readonly property bool isCurrent: configForm.cfg_timeColor.toLowerCase() === "auto"
            width: 44
            height: 22
            radius: 11
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#93c5fd" }
                GradientStop { position: 0.5; color: "#ffffff" }
                GradientStop { position: 1.0; color: "#fde68a" }
            }
            border.width: isCurrent ? 2 : 1
            border.color: isCurrent ? Kirigami.Theme.highlightColor : Qt.rgba(0.5, 0.5, 0.5, 0.55)

            QQC2.Label {
                anchors.centerIn: parent
                text: i18n("Auto")
                color: "#111827"
                font.pixelSize: 10
                font.bold: true
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: configForm.cfg_timeColor = "auto"
            }
        }

        Repeater {
            model: configForm.presetColors
            delegate: Rectangle {
                required property string modelData
                readonly property bool isCurrent: configForm.cfg_timeColor.toLowerCase() === modelData.toLowerCase()
                width: 22
                height: 22
                radius: 11
                color: modelData
                border.width: isCurrent ? 2 : 1
                border.color: isCurrent ? Kirigami.Theme.highlightColor : Qt.rgba(0.5, 0.5, 0.5, 0.55)

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: configForm.cfg_timeColor = modelData
                }
            }
        }

        QQC2.Button {
            text: i18n("Custom…")
            onClicked: timeColorDialog.open()
        }

        QQC2.Label {
            text: configForm.cfg_timeColor
            opacity: 0.75
            font.family: "monospace"
            font.pixelSize: 11
        }
    }

    KCM.SettingHighlighter {
        target: timeColorRow
        highlight: configForm.cfg_timeColor.toLowerCase() !== configForm.cfg_timeColorDefault.toLowerCase()
    }

    QtDialogs.ColorDialog {
        id: timeColorDialog
        title: i18n("Choose Lock & Login Time Color")
        selectedColor: configForm.cfg_timeColor
        onAccepted: configForm.cfg_timeColor = selectedColor.toString()
    }
}
