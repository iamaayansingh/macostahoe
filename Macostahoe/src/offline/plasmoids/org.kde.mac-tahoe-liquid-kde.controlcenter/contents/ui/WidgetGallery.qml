// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// Modified by: Aayan Singh (2026-12-26)
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.

// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import "WidgetCatalog.js" as Catalog
import "../../../org.kde.mac-tahoe-liquid-kde.notifications/contents/ui" as TahoeNotif
import "../../../org.kde.mac-tahoe-liquid-kde.batteries/contents/ui/components" as GlassComponents

// Bottom-centered Widgets picker opened from Notification Center -> "Edit Widgets".
// Displays the exact desktop widgets from Liquid KDE Settings at 1:1 desktop size and look.
Window {
    id: gallery
    title: i18n("Widgets Gallery")
    width: Screen ? Math.min(Screen.width - 48, 880) : 880
    height: Screen ? Math.min(Screen.height - 64, 620) : 620
    minimumWidth: 640
    minimumHeight: 460
    transientParent: null
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    color: "transparent"

    LayerShell.Window.scope: "widget-gallery"
    LayerShell.Window.layer: LayerShell.Window.LayerTop
    LayerShell.Window.anchors: LayerShell.Window.AnchorBottom
    LayerShell.Window.margins.bottom: 24
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand

    property int cellSize: Catalog.desktopCellSize(Screen ? Screen.height : 768)
    readonly property real screenX: Screen ? Math.round(Screen.virtualX + (Screen.width - width) / 2) : 0
    readonly property real screenY: Screen ? Math.round(Screen.virtualY + Screen.height - height - 24) : 0

    property string selectedCategory: "all"
    property string searchQuery: ""
    property var widgetConfigs: ({})
    property bool isDragging: false
    property string draggingId: ""
    property bool droppedInNotificationCenter: false
    property bool droppedInsideGallery: false

    signal addToNotificationCenter(string widgetId)
    signal addToDesktop(string widgetId, real globalX, real globalY)
    signal doneRequested()

    readonly property bool lightMode: Kirigami.Theme.textColor.r * 0.2126
                                    + Kirigami.Theme.textColor.g * 0.7152
                                    + Kirigami.Theme.textColor.b * 0.0722 < 0.5
    readonly property color fg: lightMode ? "#1d1d1f" : "#f5f5f7"
    readonly property color mutedFg: lightMode ? Qt.rgba(0.11, 0.11, 0.12, 0.65) : Qt.rgba(0.96, 0.96, 0.97, 0.65)
    readonly property color accent: {
        const c = Kirigami.Theme.highlightColor;
        return c.a > 0 ? c : (lightMode ? "#007aff" : "#0a84ff");
    }

    function filteredWidgets(): var {
        const q = gallery.searchQuery.trim().toLowerCase();
        return Catalog.CATALOG.filter(entry => {
            if (gallery.selectedCategory !== "all" && entry.category !== gallery.selectedCategory)
                return false;
            if (!q) return true;
            return entry.name.toLowerCase().includes(q)
                || entry.subtitle.toLowerCase().includes(q)
                || entry.keywords.toLowerCase().includes(q);
        });
    }

    function positionBottomCenter(): void {
        if (!Screen) return;
        x = gallery.screenX;
        y = gallery.screenY;
    }

    function openGallery(): void {
        searchQuery = "";
        selectedCategory = "all";
        positionBottomCenter();
        rootCard.slideOffsetY = 24;
        show();
        raise();
        requestActivate();
        openAnim.restart();
    }

    onClosing: doneRequested()

    Item {
        id: rootCard
        property real slideOffsetY: 0
        anchors.fill: parent
        transform: Translate { y: rootCard.slideOffsetY }

        Keys.onEscapePressed: gallery.doneRequested()

        NumberAnimation {
            id: openAnim
            target: rootCard
            property: "slideOffsetY"
            from: 24
            to: 0
            duration: 200
            easing.type: Easing.OutCubic
        }

        GlassComponents.LiquidGlass {
            id: galleryGlass
            anchors.fill: parent
            allowAutoDarken: false
            radius: 26
            roundness: 5.0
            refractThickness: 28
            refractIOR: 1.55
            refractScale: 45
            tint: gallery.lightMode ? "#eef2f7" : "#16181f"
            tintAlpha: gallery.lightMode ? 0.42 : 0.56
            chromaStrength: 0.25
            specStrength: 0.72
            blurRadius: 14
            blurAlgorithm: 0
            realtimeRefraction: false
            fallbackOpacity: gallery.lightMode ? 0.78 : 0.82
            solidMode: false
        }

        Rectangle {
            anchors.fill: parent
            radius: 26
            color: "transparent"
            border.width: 1
            border.color: gallery.lightMode ? Qt.rgba(1, 1, 1, 0.58) : Qt.rgba(1, 1, 1, 0.16)
        }

        DropArea {
            anchors.fill: parent
            onEntered: drag => {
                const t = typeof drag.getDataAsString === "function"
                    ? String(drag.getDataAsString("application/x-mactahoe-widget") || drag.getDataAsString("text/plain") || "")
                    : String(drag.text || "");
                if (t.startsWith("mactahoe-widget:")) drag.accept(Qt.CopyAction);
            }
            onDropped: drop => {
                const t = typeof drop.getDataAsString === "function"
                    ? String(drop.getDataAsString("application/x-mactahoe-widget") || drop.getDataAsString("text/plain") || "")
                    : String(drop.text || "");
                if (t.startsWith("mactahoe-widget:")) {
                    gallery.droppedInsideGallery = true;
                    drop.accept(Qt.CopyAction);
                }
            }
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // Left sidebar: Search + categories
            Item {
                Layout.preferredWidth: 196
                Layout.fillHeight: true

                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: 1
                    color: gallery.lightMode ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.10)
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    QQC.TextField {
                        id: searchField
                        Layout.fillWidth: true
                        implicitHeight: 34
                        placeholderText: i18n("Search Widgets")
                        text: gallery.searchQuery
                        onTextChanged: gallery.searchQuery = text
                        leftPadding: 30
                        color: gallery.fg
                        placeholderTextColor: gallery.mutedFg
                        font.pixelSize: 13
                        background: Rectangle {
                            radius: 17
                            color: gallery.lightMode ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(1, 1, 1, 0.12)
                            border.width: searchField.activeFocus ? 1.5 : 1
                            border.color: searchField.activeFocus ? gallery.accent : (gallery.lightMode ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.12))
                        }
                        Kirigami.Icon {
                            anchors.left: parent.left
                            anchors.leftMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14; height: 14
                            source: "edit-find-symbolic"
                            isMask: true
                            color: gallery.mutedFg
                        }
                    }

                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 3
                        model: Catalog.CATEGORIES
                        delegate: QQC.AbstractButton {
                            id: catBtn
                            required property var modelData
                            readonly property bool selected: gallery.selectedCategory === modelData.id
                            width: ListView.view.width
                            implicitHeight: 34
                            hoverEnabled: true
                            onClicked: gallery.selectedCategory = modelData.id
                            background: Rectangle {
                                radius: 10
                                color: catBtn.selected
                                    ? (gallery.lightMode ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.14))
                                    : catBtn.hovered
                                        ? (gallery.lightMode ? Qt.rgba(0, 0, 0, 0.05) : Qt.rgba(1, 1, 1, 0.07))
                                        : "transparent"
                            }
                            contentItem: RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 9
                                Rectangle {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: 6
                                    color: catBtn.modelData.color
                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        width: 13; height: 13
                                        source: catBtn.modelData.icon
                                        isMask: true
                                        color: "white"
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: catBtn.modelData.label
                                    color: gallery.fg
                                    font.pixelSize: 13
                                    font.weight: catBtn.selected ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }

            // Right side: Exact 1:1 desktop widgets + Done footer
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Flickable {
                    id: flick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: widgetsFlow.implicitHeight + 36
                    interactive: !gallery.isDragging
                    clip: true
                    QQC.ScrollBar.vertical: QQC.ScrollBar {
                        policy: QQC.ScrollBar.AsNeeded
                    }

                    Flow {
                        id: widgetsFlow
                        x: 22
                        y: 18
                        width: flick.width - 44
                        spacing: 20

                        Repeater {
                            model: gallery.visible ? gallery.filteredWidgets() : []
                            delegate: Item {
                                id: cardWrap
                                required property var modelData
                                readonly property var exactSz: Catalog.exactDesktopSize(modelData.id, gallery.cellSize)
                                width: exactSz.width
                                height: exactSz.height + 24

                                ColumnLayout {
                                    anchors.fill: parent
                                    spacing: 6

                                    Item {
                                        id: dragCard
                                        Layout.preferredWidth: cardWrap.exactSz.width
                                        Layout.preferredHeight: cardWrap.exactSz.height

                                        function triggerAdd(): void {
                                            gallery.addToNotificationCenter(cardWrap.modelData.id);
                                        }

                                        Drag.active: false
                                        Drag.dragType: Drag.Automatic
                                        Drag.supportedActions: Qt.CopyAction
                                        Drag.mimeData: ({
                                            "application/x-mactahoe-widget": "mactahoe-widget:" + cardWrap.modelData.id,
                                            "text/plain": "mactahoe-widget:" + cardWrap.modelData.id
                                        })
                                        Drag.hotSpot.x: width / 2
                                        Drag.hotSpot.y: height / 2
                                        Drag.onDragFinished: dropAction => {
                                            const finishedId = cardWrap.modelData.id;
                                            const handledInCenter = gallery.droppedInNotificationCenter || TahoeNotif.NotificationPopups.dropHandledInCenter;
                                            const handledInGallery = gallery.droppedInsideGallery;
                                            dragCard.Drag.active = false;
                                            cardDragMouse.dragArmed = false;
                                            cardDragMouse.dragStarted = false;
                                            gallery.isDragging = false;
                                            gallery.draggingId = "";
                                            if (TahoeNotif.NotificationPopups.draggingSource === "gallery") {
                                                TahoeNotif.NotificationPopups.draggingWidgetId = "";
                                                TahoeNotif.NotificationPopups.draggingSource = "";
                                                TahoeNotif.NotificationPopups.dropHandledInCenter = false;
                                            }
                                            if (!handledInCenter && !handledInGallery && dropAction === Qt.IgnoreAction) {
                                                gallery.addToDesktop(finishedId, 0, 0);
                                            }
                                        }

                                        property bool hasGrab: false
                                        MouseArea {
                                            id: cardDragMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            preventStealing: true
                                            z: 30
                                            cursorShape: dragStarted ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                                            property bool dragArmed: false
                                            property bool dragStarted: false
                                            property real pressX: 0
                                            property real pressY: 0

                                            onEntered: {
                                                if (!dragCard.hasGrab && dragCard.width > 0 && dragCard.height > 0) {
                                                    dragCard.grabToImage(res => {
                                                        if (res && res.url) {
                                                            dragCard.Drag.imageSource = res.url;
                                                            dragCard.hasGrab = true;
                                                        }
                                                    });
                                                }
                                            }
                                            onPressed: mouse => {
                                                pressX = mouse.x;
                                                pressY = mouse.y;
                                                dragArmed = true;
                                                dragStarted = false;
                                            }
                                            onPositionChanged: mouse => {
                                                if (!dragArmed || dragStarted) return;
                                                const dragThreshold = (Qt.styleHints && typeof Qt.styleHints.startDragDistance === "number")
                                                    ? Qt.styleHints.startDragDistance : 8;
                                                if (Math.hypot(mouse.x - pressX, mouse.y - pressY) >= dragThreshold) {
                                                    dragStarted = true;
                                                    gallery.droppedInNotificationCenter = false;
                                                    gallery.droppedInsideGallery = false;
                                                    gallery.draggingId = cardWrap.modelData.id;
                                                    gallery.isDragging = true;
                                                    TahoeNotif.NotificationPopups.dropHandledInCenter = false;
                                                    TahoeNotif.NotificationPopups.draggingWidgetId = cardWrap.modelData.id;
                                                    TahoeNotif.NotificationPopups.draggingSource = "gallery";
                                                    dragCard.Drag.active = true;
                                                }
                                            }
                                            onClicked: {
                                                if (!dragStarted) dragCard.triggerAdd();
                                            }
                                            onReleased: {
                                                dragArmed = false;
                                                dragStarted = false;
                                            }
                                            onCanceled: {
                                                dragArmed = false;
                                                dragStarted = false;
                                            }
                                        }

                                        // Exact 1:1 desktop widget (zero scaling, zero extra box)
                                        Item {
                                            id: previewHost
                                            anchors.fill: parent
                                            enabled: false
                                            readonly property bool isBattery: cardWrap.modelData.id.startsWith("batteries-")

                                            Loader {
                                                anchors.fill: parent
                                                active: gallery.visible && previewHost.isBattery
                                                source: active ? "../../../org.kde.mac-tahoe-liquid-kde.batteries/contents/ui/BatteriesWidget.qml" : ""
                                                onLoaded: {
                                                    item.variant = cardWrap.modelData.id.replace("batteries-", "");
                                                    item.anchors.centerIn = item.parent;
                                                }
                                            }

                                            Loader {
                                                anchors.fill: parent
                                                active: gallery.visible && !previewHost.isBattery && !!cardWrap.modelData.plugin
                                                source: active ? Qt.resolvedUrl("../../../" + cardWrap.modelData.plugin + "/contents/ui/EmbeddedWidget.qml") : ""
                                                onLoaded: {
                                                    const pluginId = cardWrap.modelData.plugin || "";
                                                    item.configValues = Qt.binding(() => (gallery.widgetConfigs && pluginId && gallery.widgetConfigs[pluginId]) ? gallery.widgetConfigs[pluginId] : ({}));
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        text: cardWrap.modelData.name
                                        color: gallery.fg
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                }

                // Bottom footer: hint + Done pill button
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48

                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 1
                        color: gallery.lightMode ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.10)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 16
                        spacing: 10

                        Text {
                            Layout.fillWidth: true
                            text: i18n("Click or drag a widget to Notification Center or your desktop")
                            color: gallery.mutedFg
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }

                        QQC.AbstractButton {
                            id: doneBtn
                            implicitWidth: 68
                            implicitHeight: 28
                            hoverEnabled: true
                            onClicked: gallery.doneRequested()
                            background: Rectangle {
                                radius: 14
                                color: doneBtn.down ? Qt.darker(gallery.accent, 1.12)
                                     : doneBtn.hovered ? Qt.lighter(gallery.accent, 1.08)
                                     : gallery.accent
                            }
                            contentItem: Text {
                                text: i18n("Done")
                                color: "white"
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }
            }
        }
    }
}
