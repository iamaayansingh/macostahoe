import QtQuick
import QtCore
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

QQC2.Popup {
    id: menuRoot

    property var folderModel: null
    property var folderViewItem: null
    property Item targetItem: null
    property string folderPath: ""
    property string folderName: ""
    property string activeColor: "none"
    property bool darkSurface: (Kirigami.Theme.backgroundColor.r * 0.299
        + Kirigami.Theme.backgroundColor.g * 0.587
        + Kirigami.Theme.backgroundColor.b * 0.114) < 0.5

    readonly property color textColor: darkSurface ? "#f5f5f7" : "#1d1d1f"
    readonly property color mutedTextColor: darkSurface ? "#a1a1aa" : "#6e6e73"
    readonly property color sepColor: darkSurface ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.11)
    readonly property color panelColor: darkSurface ? Qt.rgba(0.14, 0.14, 0.16, 0.94) : Qt.rgba(0.97, 0.97, 0.99, 0.95)
    readonly property color borderColor: darkSurface ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(0, 0, 0, 0.12)
    readonly property string homeDir: String(StandardPaths.writableLocation(StandardPaths.HomeLocation)).replace(/^file:\/\//, "")
    readonly property string desktopDir: String(StandardPaths.writableLocation(StandardPaths.DesktopLocation)).replace(/^file:\/\//, "")
    readonly property string helperBin: shQuote(homeDir + "/.local/bin/mac-tahoe-folder-customize")

    readonly property var colorDots: [
        { key: "red",    label: "Red",    swatch: "#ff453a" },
        { key: "orange", label: "Orange", swatch: "#ff9f0a" },
        { key: "blue",   label: "Blue",   swatch: "#3b9eff" },
        { key: "yellow", label: "Yellow", swatch: "#ffd426" },
        { key: "green",  label: "Green",  swatch: "#32d74b" },
        { key: "purple", label: "Purple", swatch: "#bf5af2" },
        { key: "grey",   label: "Gray",   swatch: "#8e8e93" }
    ]

    width: 242
    padding: 6
    modal: false
    focus: true
    closePolicy: QQC2.Popup.CloseOnEscape | QQC2.Popup.CloseOnPressOutside

    function shQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    function resolveFolderPath(rawBase, itemName, isLink, linkDest) {
        if (isLink && linkDest) {
            const ld = String(linkDest);
            if (ld.startsWith("file://")) {
                return decodeURIComponent(ld.replace(/^file:\/\//, ""));
            }
            if (ld.startsWith("desktop:/")) {
                const sub = decodeURIComponent(ld.replace(/^desktop:\/*/, ""));
                return sub ? (desktopDir + "/" + sub) : desktopDir;
            }
            if (ld.startsWith("/")) {
                return ld;
            }
        }
        const b = String(rawBase || "");
        let baseDir = "";
        if (b.startsWith("desktop:/")) {
            const sub = decodeURIComponent(b.replace(/^desktop:\/*/, "").replace(/\/+$/, ""));
            baseDir = sub ? (desktopDir + "/" + sub) : desktopDir;
        } else if (b.startsWith("file://")) {
            baseDir = decodeURIComponent(b.replace(/^file:\/\//, "").replace(/\/+$/, ""));
        } else if (b.startsWith("/")) {
            baseDir = b.replace(/\/+$/, "");
        } else {
            baseDir = desktopDir;
        }
        return itemName ? (baseDir + "/" + itemName) : baseDir;
    }

    function openForFolder(item, path, name, px, py) {
        targetItem = item;
        folderPath = path;
        folderName = name;
        activeColor = "none";

        const estH = Math.max(implicitHeight, contentCol.implicitHeight + 12);
        const maxX = Math.max(8, (parent ? parent.width : 1280) - width - 8);
        const maxY = Math.max(8, (parent ? parent.height : 720) - estH - 8);
        x = Math.max(8, Math.min(px, maxX));
        y = Math.max(8, Math.min(py, maxY));

        if (folderPath.length > 0) {
            statusSource.connectSource(helperBin + " --status " + shQuote(folderPath));
        }
        open();
    }

    function runHelper(args) {
        execSource.connectSource(helperBin + " " + args);
    }

    Timer {
        id: refreshTimer
        interval: 40
        repeat: false
        onTriggered: {
            if (menuRoot.folderModel) {
                menuRoot.folderModel.refresh();
            }
        }
    }

    P5Support.DataSource {
        id: statusSource
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName);
            const raw = (data["stdout"] || "").trim();
            if (!raw) return;
            try {
                const parsed = JSON.parse(raw);
                if (parsed.activeColor !== undefined) {
                    menuRoot.activeColor = String(parsed.activeColor);
                }
                if (typeof parsed.dark === "boolean") {
                    menuRoot.darkSurface = parsed.dark;
                }
            } catch (e) {}
        }
    }

    P5Support.DataSource {
        id: execSource
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName);
            if (menuRoot.folderModel) {
                menuRoot.folderModel.refresh();
            }
            refreshTimer.restart();
        }
    }

    background: Item {
        Rectangle {
            id: bgCard
            anchors.fill: parent
            radius: 14
            color: menuRoot.panelColor
            border.width: 1
            border.color: menuRoot.borderColor
            layer.enabled: true
            layer.effect: DropShadow {
                horizontalOffset: 0
                verticalOffset: 6
                radius: 18
                samples: 25
                color: menuRoot.darkSurface ? "#80000000" : "#35000000"
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: 13
                color: "transparent"
                border.width: 1
                border.color: menuRoot.darkSurface ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.45)
            }
        }
    }

    component MenuRow: QQC2.AbstractButton {
        id: rowBtn
        property string iconName: ""
        property bool hasChevron: false
        property bool destructive: false
        signal triggered()

        Layout.fillWidth: true
        implicitHeight: 26
        hoverEnabled: true

        onClicked: {
            menuRoot.close();
            triggered();
        }

        background: Rectangle {
            radius: 7
            color: rowBtn.hovered
                ? (rowBtn.destructive ? "#ef4444" : Kirigami.Theme.highlightColor)
                : "transparent"
        }

        contentItem: RowLayout {
            spacing: 8
            Item { width: 2 }
            Kirigami.Icon {
                Layout.preferredWidth: 15
                Layout.preferredHeight: 15
                source: rowBtn.iconName
                color: rowBtn.hovered ? "#ffffff" : menuRoot.textColor
                visible: rowBtn.iconName.length > 0
            }
            QQC2.Label {
                Layout.fillWidth: true
                text: rowBtn.text
                elide: Text.ElideRight
                font.pixelSize: 13
                color: rowBtn.hovered ? "#ffffff" : menuRoot.textColor
            }
            QQC2.Label {
                visible: rowBtn.hasChevron
                text: "›"
                font.pixelSize: 15
                color: rowBtn.hovered ? "#ffffff" : menuRoot.mutedTextColor
            }
            Item { width: 2 }
        }
    }

    component MenuSep: Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        Layout.topMargin: 3
        Layout.bottomMargin: 3
        implicitHeight: 1
        color: menuRoot.sepColor
    }

    contentItem: ColumnLayout {
        id: contentCol
        spacing: 1

        MenuRow {
            text: i18n("Open")
            iconName: "folder-open"
            onTriggered: {
                if (menuRoot.folderModel) menuRoot.folderModel.runSelected();
            }
        }

        MenuRow {
            text: i18n("Move to Trash")
            iconName: "user-trash"
            onTriggered: {
                const act = menuRoot.folderModel ? menuRoot.folderModel.action("trash") : null;
                if (act && act.enabled) act.trigger();
                else if (menuRoot.folderModel) menuRoot.folderModel.moveSelectedToTrash();
            }
        }

        MenuSep {}

        MenuRow {
            text: i18n("Get Info")
            iconName: "dialog-information"
            onTriggered: {
                if (menuRoot.folderModel) menuRoot.folderModel.openPropertiesDialog();
            }
        }

        MenuRow {
            text: i18n("Rename")
            iconName: "edit-rename"
            onTriggered: {
                if (menuRoot.folderViewItem) menuRoot.folderViewItem.rename();
            }
        }

        MenuRow {
            text: menuRoot.folderName.length > 0
                ? i18n("Compress \"%1\"", menuRoot.folderName)
                : i18n("Compress")
            iconName: "archive-insert"
            onTriggered: {
                if (menuRoot.folderPath.length > 0) {
                    menuRoot.runHelper("--compress " + menuRoot.shQuote(menuRoot.folderPath));
                }
            }
        }

        MenuRow {
            text: i18n("Duplicate")
            iconName: "edit-copy"
            onTriggered: {
                if (menuRoot.folderPath.length > 0) {
                    menuRoot.runHelper("--duplicate " + menuRoot.shQuote(menuRoot.folderPath));
                }
            }
        }

        MenuSep {}

        MenuRow {
            text: i18n("Copy")
            iconName: "edit-copy"
            onTriggered: {
                if (menuRoot.folderModel) menuRoot.folderModel.copy();
            }
        }

        MenuRow {
            text: i18n("Cut")
            iconName: "edit-cut"
            onTriggered: {
                if (menuRoot.folderModel) menuRoot.folderModel.cut();
            }
        }

        MenuRow {
            text: i18n("Share…")
            iconName: "document-share"
            onTriggered: {
                if (menuRoot.folderPath.length > 0) {
                    menuRoot.runHelper("--share " + menuRoot.shQuote(menuRoot.folderPath));
                }
            }
        }

        MenuSep {}

        // 7 circular color tag dots matching macOS Tahoe Finder menu
        Item {
            Layout.fillWidth: true
            implicitHeight: 32

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 0

                Repeater {
                    model: menuRoot.colorDots
                    delegate: Item {
                        required property var modelData
                        readonly property bool isActive: menuRoot.activeColor === modelData.key
                        Layout.fillWidth: true
                        implicitHeight: 26

                        Rectangle {
                            id: dotCircle
                            anchors.centerIn: parent
                            width: 21
                            height: 21
                            radius: 10.5
                            color: modelData.swatch
                            scale: dotMouse.containsMouse ? 1.15 : 1.0
                            border.width: isActive ? 2 : 1
                            border.color: isActive
                                ? (menuRoot.darkSurface ? "#ffffff" : "#1d1d1f")
                                : (menuRoot.darkSurface ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.16))

                            Behavior on scale {
                                NumberAnimation { duration: 100; easing.type: Easing.OutQuad }
                            }

                            QQC2.Label {
                                anchors.centerIn: parent
                                visible: isActive
                                text: "✓"
                                font.pixelSize: 12
                                font.bold: true
                                color: "#ffffff"
                            }
                        }

                        MouseArea {
                            id: dotMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                menuRoot.close();
                                if (menuRoot.folderPath.length > 0) {
                                    menuRoot.runHelper("--color " + modelData.key + " " + menuRoot.shQuote(menuRoot.folderPath));
                                }
                            }
                        }
                    }
                }
            }
        }

        MenuRow {
            text: i18n("Customize Folder…")
            iconName: "tag"
            onTriggered: {
                if (menuRoot.folderPath.length > 0) {
                    menuRoot.runHelper("--dialog " + menuRoot.shQuote(menuRoot.folderPath));
                }
            }
        }

        MenuSep {}

        MenuRow {
            text: i18n("Services")
            iconName: "configure"
            hasChevron: true
            onTriggered: {
                const m = menuRoot.folderModel;
                const tgt = menuRoot.targetItem;
                if (m && tgt) {
                    Qt.callLater(function() {
                        m.openContextMenu(tgt, Qt.NoModifier);
                    });
                }
            }
        }
    }
}
