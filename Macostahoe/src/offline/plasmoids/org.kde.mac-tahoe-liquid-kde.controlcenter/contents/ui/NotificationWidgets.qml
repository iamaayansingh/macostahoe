// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// Modified by: Aayan Singh (2026-12-22)
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.

// SPDX-License-Identifier: GPL-3.0-or-later
// Live Notification Center widgets with Control-Center-style 2-column grid editing:
// drag-to-move with live bump reflow, persistent ListModel 60fps glide animations,
// align left/right, move up/down, variant/size switching, auto-align, and liquid-glass "-" badges.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as QQC
import "WidgetCatalog.js" as Catalog

Item {
    id: grid
    property var items: []
    property var widgetConfigs: ({})
    property bool editing: false
    property bool externalDropHover: false
    property int hoverRow: -1
    property int hoverCol: -1
    property int cellSize: Catalog.desktopCellSize(Screen ? Screen.height : 768)

    readonly property bool draggingActive: dragUid !== ""
    property string dragUid: ""
    property var dragStartItems: []
    property int dragHoverRow: -1
    property int dragHoverCol: -1
    property int dragLastHoverRow: -1
    property int dragLastHoverCol: -1
    property int dragSpanW: 1
    property int dragSpanH: 1

    signal layoutCommitted(var nextItems)
    signal removeRequested(string uid)

    width: Catalog.panelContentWidth(Screen ? Screen.height : 768)
    readonly property int gap: Catalog.GAP
    implicitHeight: Math.max(Catalog.totalHeight(liveItems, grid.cellSize), dragPreviewBottom)
    readonly property real dragPreviewBottom: dragUid !== "" && dragHoverRow >= 0
        ? (dragHoverRow + dragSpanH) * (grid.cellSize + Catalog.GAP) - Catalog.GAP
        : 0

    property var liveItems: []
    property string _menuUid: ""

    onItemsChanged: {
        if (dragUid !== "") return;
        syncModel(items);
    }

    function syncModel(list): void {
        const arr = Array.isArray(list) ? list : [];
        liveItems = Catalog.cloneItems(arr);

        const nextUids = {};
        for (let i = 0; i < arr.length; ++i) nextUids[arr[i].uid] = true;

        for (let i = widgetsModel.count - 1; i >= 0; --i) {
            if (!nextUids[widgetsModel.get(i).uid]) widgetsModel.remove(i);
        }
        for (let i = 0; i < arr.length; ++i) {
            const it = arr[i];
            let foundIdx = -1;
            for (let m = 0; m < widgetsModel.count; ++m) {
                if (widgetsModel.get(m).uid === it.uid) { foundIdx = m; break; }
            }
            if (foundIdx === -1) {
                widgetsModel.append({ uid: it.uid, widgetId: it.id, row: it.row, col: it.col });
            } else {
                const rowObj = widgetsModel.get(foundIdx);
                if (rowObj.widgetId !== it.id) widgetsModel.setProperty(foundIdx, "widgetId", it.id);
                if (rowObj.row !== it.row) widgetsModel.setProperty(foundIdx, "row", it.row);
                if (rowObj.col !== it.col) widgetsModel.setProperty(foundIdx, "col", it.col);
            }
        }
    }

    function applyEdit(nextItems, commit): void {
        syncModel(nextItems);
        if (commit) layoutCommitted(nextItems);
    }

    function openMenuFor(uid, anchorItem): void {
        _menuUid = uid;
        widgetMenu.popup(anchorItem, anchorItem ? anchorItem.width - widgetMenu.width : 0, anchorItem ? 24 : 0);
    }

    function widgetRectByUid(uid): var {
        for (let i = 0; i < liveItems.length; ++i) {
            if (liveItems[i].uid === uid) return Catalog.pixelRectFor(liveItems[i], grid.cellSize);
        }
        return null;
    }

    function collectSurfaces(targetItem, clipTop, clipBottom): var {
        const out = [];
        for (let i = 0; i < rep.count; ++i) {
            const slot = rep.itemAt(i);
            if (!slot || !slot.visible) continue;
            const pt = slot.mapToItem(targetItem, 0, 0);
            const pad = grid.editing ? 6 : 0;
            const top = Math.max(pt.y - pad, clipTop);
            const bot = Math.min(pt.y + slot.height + (grid.editing ? 4 : 0), clipBottom);
            if (bot > top) {
                out.push({
                    x: pt.x - pad,
                    y: top,
                    width: slot.width + pad * 2,
                    height: bot - top,
                    radius: Math.round(Math.min(slot.width, slot.height) * 0.22),
                    glass: false
                });
            }
        }
        return out;
    }

    ListModel { id: widgetsModel }

    // Ghost target slot indicator (matches Control Center's edit reflow placeholder)
    Rectangle {
        id: ghostSlot
        visible: grid.editing && ((grid.dragUid !== "" && grid.dragHoverRow >= 0)
                 || (grid.externalDropHover && grid.hoverRow >= 0))
        readonly property int gRow: grid.dragUid !== "" ? grid.dragHoverRow : grid.hoverRow
        readonly property int gCol: grid.dragUid !== "" ? grid.dragHoverCol : grid.hoverCol
        readonly property int gW: grid.dragUid !== "" ? grid.dragSpanW : 1
        readonly property int gH: grid.dragUid !== "" ? grid.dragSpanH : 1
        x: Math.max(0, gCol) * (grid.cellSize + Catalog.GAP)
        y: Math.max(0, gRow) * (grid.cellSize + Catalog.GAP)
        width: gW * grid.cellSize + (gW - 1) * Catalog.GAP
        height: gH * grid.cellSize + (gH - 1) * Catalog.GAP
        radius: 26
        z: 5
        color: Qt.rgba(1, 1, 1, 0.14)
        border.width: 1.5
        border.color: Qt.rgba(1, 1, 1, 0.42)
        Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    }

    Repeater {
        id: rep
        model: widgetsModel
        delegate: Item {
            id: slot
            required property string uid
            required property string widgetId
            required property int row
            required property int col

            readonly property var entry: Catalog.entryById(widgetId)
            readonly property var span: Catalog.spanFor(widgetId)
            readonly property var box: Catalog.pixelRectFor({ uid: uid, id: widgetId, row: row, col: col }, grid.cellSize)
            readonly property bool isBattery: widgetId.startsWith("batteries-")
            readonly property bool isDragging: grid.dragUid === uid

            property real dragCursorX: 0
            property real dragCursorY: 0
            property real settleOffsetX: 0
            property real settleOffsetY: 0
            property bool settling: false
            property real spawnScale: 1.0

            Component.onCompleted: {
                if (grid.editing) {
                    spawnScale = 0.86;
                    spawnAnim.start();
                }
            }
            NumberAnimation {
                id: spawnAnim
                target: slot
                property: "spawnScale"
                to: 1.0
                duration: 180
                easing.type: Easing.OutBack
            }
            ParallelAnimation {
                id: settleAnim
                onStopped: slot.settling = false
                NumberAnimation { target: slot; property: "settleOffsetX"; to: 0; duration: 200; easing.type: Easing.OutCubic }
                NumberAnimation { target: slot; property: "settleOffsetY"; to: 0; duration: 200; easing.type: Easing.OutCubic }
            }

            x: isDragging ? dragCursorX : (box.x + settleOffsetX)
            y: isDragging ? dragCursorY : (box.y + settleOffsetY)
            width: box.width
            height: box.height
            z: (isDragging || settling) ? 90 : 10
            scale: (isDragging ? 1.05 : 1.0) * spawnScale

            Behavior on x { enabled: !slot.isDragging && !slot.settling; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: !slot.isDragging && !slot.settling; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

            // Soft liquid-glass lift sheen while held/dragged (matches ControlView.qml)
            Rectangle {
                z: 2
                anchors.fill: parent
                anchors.margins: -1
                radius: Math.round(Math.min(slot.width, slot.height) * 0.22)
                visible: opacity > 0.01
                opacity: slot.isDragging ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.24) }
                    GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.10) }
                    GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.16) }
                }
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.52)
            }

            // Batteries (fills responsive macOS Tahoe Notification Center grid slot)
            Loader {
                anchors.fill: parent
                active: slot.isBattery
                source: active ? "../../../org.kde.mac-tahoe-liquid-kde.batteries/contents/ui/BatteriesWidget.qml" : ""
                onLoaded: {
                    item.variant = Qt.binding(() => slot.widgetId.replace("batteries-", ""));
                    item.anchors.fill = item.parent;
                }
            }

            // All 14 Liquid KDE Settings widgets (real EmbeddedWidget loaded from com.jaxparrow07.macoswidgets.*)
            Loader {
                anchors.fill: parent
                active: !slot.isBattery && !!slot.entry && !!slot.entry.plugin
                source: active ? Qt.resolvedUrl("../../../" + (slot.entry ? slot.entry.plugin : "") + "/contents/ui/EmbeddedWidget.qml") : ""
                onLoaded: {
                    const pluginId = slot.entry ? slot.entry.plugin : "";
                    item.configValues = Qt.binding(() => (grid.widgetConfigs && pluginId && grid.widgetConfigs[pluginId]) ? grid.widgetConfigs[pluginId] : ({}));
                }
            }

            // Edit-mode drag & right-click alignment overlay (matches Control Center's dragArea)
            MouseArea {
                id: tileDragMouse
                anchors.fill: parent
                enabled: grid.editing
                visible: grid.editing
                z: 40
                preventStealing: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: slot.isDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                property real grabOffsetX: 0
                property real grabOffsetY: 0

                onPressed: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        grid.openMenuFor(slot.uid, slot);
                        mouse.accepted = true;
                        return;
                    }
                    settleAnim.stop();
                    slot.settling = false;
                    slot.settleOffsetX = 0;
                    slot.settleOffsetY = 0;
                    const pt = tileDragMouse.mapToItem(grid, mouse.x, mouse.y);
                    slot.dragCursorX = slot.box.x;
                    slot.dragCursorY = slot.box.y;
                    grabOffsetX = pt.x - slot.box.x;
                    grabOffsetY = pt.y - slot.box.y;
                    grid.dragStartItems = Catalog.cloneItems(grid.liveItems);
                    grid.dragUid = slot.uid;
                    grid.dragSpanW = slot.span.w;
                    grid.dragSpanH = slot.span.h;
                    grid.dragHoverRow = slot.row;
                    grid.dragHoverCol = slot.col;
                    grid.dragLastHoverRow = slot.row;
                    grid.dragLastHoverCol = slot.col;
                }
                onPositionChanged: mouse => {
                    if (!slot.isDragging) return;
                    const pt = tileDragMouse.mapToItem(grid, mouse.x, mouse.y);
                    slot.dragCursorX = pt.x - grabOffsetX;
                    slot.dragCursorY = pt.y - grabOffsetY;
                    const targetX = slot.dragCursorX + grid.cellSize / 2;
                    const targetY = slot.dragCursorY + grid.cellSize / 2;
                    const hc = Math.max(0, Math.min(Catalog.COLS - slot.span.w, Math.floor(targetX / (grid.cellSize + Catalog.GAP))));
                    const hr = Math.max(0, Math.min(Catalog.MAX_ROWS - slot.span.h, Math.floor(targetY / (grid.cellSize + Catalog.GAP))));
                    grid.dragHoverCol = hc;
                    grid.dragHoverRow = hr;
                    if (hr !== grid.dragLastHoverRow || hc !== grid.dragLastHoverCol) {
                        grid.dragLastHoverRow = hr;
                        grid.dragLastHoverCol = hc;
                        const next = Catalog.moveWithBump(grid.dragStartItems, slot.uid, hr, hc);
                        grid.applyEdit(next, false);
                    }
                }
                onReleased: {
                    if (!slot.isDragging) return;
                    const startX = slot.dragCursorX;
                    const startY = slot.dragCursorY;
                    slot.settling = true;
                    const committed = Catalog.compactWidgets(grid.liveItems);
                    grid.applyEdit(committed, true);
                    const updatedBox = grid.widgetRectByUid(slot.uid) || slot.box;
                    slot.settleOffsetX = startX - updatedBox.x;
                    slot.settleOffsetY = startY - updatedBox.y;
                    grid.dragUid = "";
                    grid.dragStartItems = [];
                    grid.dragHoverRow = -1;
                    grid.dragHoverCol = -1;
                    grid.dragLastHoverRow = -1;
                    grid.dragLastHoverCol = -1;
                    settleAnim.restart();
                }
                onCanceled: {
                    const startX = slot.dragCursorX;
                    const startY = slot.dragCursorY;
                    slot.settling = true;
                    if (grid.dragStartItems.length > 0) {
                        grid.applyEdit(grid.dragStartItems, false);
                    }
                    slot.settleOffsetX = startX - slot.box.x;
                    slot.settleOffsetY = startY - slot.box.y;
                    grid.dragUid = "";
                    grid.dragStartItems = [];
                    grid.dragHoverRow = -1;
                    grid.dragHoverCol = -1;
                    grid.dragLastHoverRow = -1;
                    grid.dragLastHoverCol = -1;
                    settleAnim.restart();
                }
            }

            // Watery liquid-glass "-" remove badge (matches ControlView.qml minusBadge)
            Item {
                id: minusBadge
                visible: grid.editing
                opacity: slot.isDragging ? 0.0 : 1.0
                Behavior on opacity { NumberAnimation { duration: 100 } }
                x: -6; y: -6
                width: 24; height: 24
                z: 120
                Rectangle { x: 1; y: 2; width: 22; height: 22; radius: 11; color: "#000000"; opacity: 0.24 }
                Rectangle {
                    x: 1; y: 1; width: 22; height: 22; radius: 11
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: minusMouse.pressed ? Qt.rgba(0.82, 0.85, 0.91, 0.84) : minusMouse.containsMouse ? Qt.rgba(0.98, 0.99, 1.0, 0.94) : Qt.rgba(0.94, 0.96, 1.0, 0.84) }
                        GradientStop { position: 0.48; color: minusMouse.pressed ? Qt.rgba(0.72, 0.76, 0.83, 0.72) : minusMouse.containsMouse ? Qt.rgba(0.88, 0.92, 0.98, 0.84) : Qt.rgba(0.82, 0.86, 0.93, 0.70) }
                        GradientStop { position: 1.0; color: minusMouse.pressed ? Qt.rgba(0.70, 0.74, 0.82, 0.78) : minusMouse.containsMouse ? Qt.rgba(0.86, 0.90, 0.97, 0.90) : Qt.rgba(0.76, 0.81, 0.90, 0.78) }
                    }
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.74)
                    Rectangle { anchors.fill: parent; anchors.margins: 0.5; radius: 10.5; color: "transparent"; border.width: 0.75; border.color: Qt.rgba(0, 0, 0, 0.14) }
                    Rectangle { x: 4; y: 2; width: 14; height: 6; radius: 3; color: Qt.rgba(1, 1, 1, 0.40) }
                    Rectangle { anchors.centerIn: parent; width: 11; height: 2.5; radius: 1.25; color: "#1d1d1f" }
                }
                MouseArea {
                    id: minusMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        mouse.accepted = true;
                        grid.removeRequested(slot.uid);
                    }
                }
            }

            // Liquid-glass "..." alignment & edit pill at top-right in Edit mode
            Item {
                id: alignBadge
                visible: grid.editing
                opacity: slot.isDragging ? 0.0 : 1.0
                Behavior on opacity { NumberAnimation { duration: 100 } }
                x: slot.width - 20; y: -6
                width: 24; height: 24
                z: 120
                Rectangle { x: 1; y: 2; width: 22; height: 22; radius: 11; color: "#000000"; opacity: 0.22 }
                Rectangle {
                    x: 1; y: 1; width: 22; height: 22; radius: 11
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: alignMouse.containsMouse ? Qt.rgba(0.98, 0.99, 1.0, 0.94) : Qt.rgba(0.94, 0.96, 1.0, 0.84) }
                        GradientStop { position: 1.0; color: alignMouse.containsMouse ? Qt.rgba(0.86, 0.90, 0.97, 0.90) : Qt.rgba(0.76, 0.81, 0.90, 0.78) }
                    }
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.74)
                    Text {
                        anchors.centerIn: parent
                        text: "•••"
                        color: "#1d1d1f"
                        font.pixelSize: 9
                        font.weight: Font.Bold
                    }
                }
                MouseArea {
                    id: alignMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        mouse.accepted = true;
                        grid.openMenuFor(slot.uid, slot);
                    }
                }
            }
        }
    }

    // Alignment & reorder menu (right-click OR click "..." badge in Edit mode; no resize/extension)
    QQC.Menu {
        id: widgetMenu
        readonly property var currentItem: Catalog.findByUid(grid.liveItems, grid._menuUid)
        readonly property var currentSpan: currentItem ? Catalog.spanFor(currentItem.id) : ({ w: 1, h: 1 })

        QQC.MenuItem {
            visible: widgetMenu.currentItem && widgetMenu.currentSpan.w === 1 && widgetMenu.currentItem.col !== 0
            height: visible ? implicitHeight : 0
            text: i18n("Align Left")
            onTriggered: grid.applyEdit(Catalog.alignWidget(grid.liveItems, grid._menuUid, 0), true)
        }
        QQC.MenuItem {
            visible: widgetMenu.currentItem && widgetMenu.currentSpan.w === 1 && widgetMenu.currentItem.col !== 1
            height: visible ? implicitHeight : 0
            text: i18n("Align Right")
            onTriggered: grid.applyEdit(Catalog.alignWidget(grid.liveItems, grid._menuUid, 1), true)
        }
        QQC.MenuItem {
            visible: widgetMenu.currentItem && widgetMenu.currentItem.row > 0
            height: visible ? implicitHeight : 0
            text: i18n("Move Up")
            onTriggered: grid.applyEdit(Catalog.compactWidgets(Catalog.stepWidget(grid.liveItems, grid._menuUid, -1, 0)), true)
        }
        QQC.MenuItem {
            visible: !!widgetMenu.currentItem
            height: visible ? implicitHeight : 0
            text: i18n("Move Down")
            onTriggered: grid.applyEdit(Catalog.compactWidgets(Catalog.stepWidget(grid.liveItems, grid._menuUid, 1, 0)), true)
        }
        QQC.MenuSeparator {}
        QQC.MenuItem {
            text: i18n("Auto-Align Grid")
            onTriggered: grid.applyEdit(Catalog.compactWidgets(grid.liveItems), true)
        }
        QQC.MenuItem {
            text: i18n("Remove Widget")
            onTriggered: grid.removeRequested(grid._menuUid)
        }
    }
}
