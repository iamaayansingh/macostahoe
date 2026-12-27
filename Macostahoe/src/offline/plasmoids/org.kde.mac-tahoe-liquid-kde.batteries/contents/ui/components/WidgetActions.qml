import QtQuick
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import "styleCodec.js" as StyleCodec

// Right-click menu entries shared by every widget. Use as:
//   WidgetActions { id: commonActions }
//   Plasmoid.contextualActions: commonActions.list   // or extras.concat(commonActions.list)
Item {
    id: actions

    // Reads the clipboard through a hidden text field (no QML clipboard API).
    QQC2.TextField {
        id: clipboardBridge
        visible: false
    }

    readonly property PlasmaCore.Action separatorTop: PlasmaCore.Action { isSeparator: true }

    readonly property PlasmaCore.Action pasteStyle: PlasmaCore.Action {
        text: i18n("Apply Copied Style")
        icon.name: "edit-paste"
        onTriggered: {
            clipboardBridge.text = ""
            clipboardBridge.paste()
            StyleCodec.apply(plasmoid.configuration, clipboardBridge.text)
        }
    }

    readonly property var list: [separatorTop, pasteStyle]
}
