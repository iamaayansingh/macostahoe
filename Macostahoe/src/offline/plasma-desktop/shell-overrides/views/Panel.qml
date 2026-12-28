/*
    SPDX-FileCopyrightText: 2012 Marco Martin <mart@kde.org>

    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQml

import org.kde.plasma.core as PlasmaCore
import org.kde.ksvg as KSvg
import org.kde.taskmanager as TaskManager
import org.kde.kwindowsystem
import org.kde.kirigami as Kirigami
import org.kde.plasma.shell.panel as Panel

import org.kde.plasma.plasmoid

Item {
    id: root

    property Item containment
    readonly property bool isTopPanel: Boolean(containment?.plasmoid && (containment.plasmoid.location === PlasmaCore.Types.TopEdge || containment.plasmoid.location === 3))
    property bool hasTopPanelSvg: false
    property bool hasSolidTopPanelSvg: false

    readonly property string activePanelBackground: (root.isTopPanel && root.hasTopPanelSvg) ? "widgets/top-panel-background" : "widgets/panel-background"
    readonly property string activeSolidPanelBackground: (root.isTopPanel && root.hasSolidTopPanelSvg) ? "solid/widgets/top-panel-background" : "solid/widgets/panel-background"

    function updateTopPanelThemeAvailability() {
        hasTopPanelSvg = topPanelSvgProbe.hasElement("center");
        hasSolidTopPanelSvg = solidTopPanelSvgProbe.hasElement("center");
    }

    KSvg.FrameSvgItem {
        id: topPanelSvgProbe
        visible: false
        imagePath: "widgets/top-panel-background"
        onRepaintNeeded: root.updateTopPanelThemeAvailability()
        onStatusChanged: root.updateTopPanelThemeAvailability()
        onFromCurrentImageSetChanged: root.updateTopPanelThemeAvailability()
        Component.onCompleted: root.updateTopPanelThemeAvailability()
    }
    KSvg.FrameSvgItem {
        id: solidTopPanelSvgProbe
        visible: false
        imagePath: "solid/widgets/top-panel-background"
        onRepaintNeeded: root.updateTopPanelThemeAvailability()
        onStatusChanged: root.updateTopPanelThemeAvailability()
        onFromCurrentImageSetChanged: root.updateTopPanelThemeAvailability()
        Component.onCompleted: root.updateTopPanelThemeAvailability()
    }

    property bool floatingPrefix: floatingPanelSvg.usedPrefix === "floating"
    readonly property bool verticalPanel: containment?.plasmoid?.formFactor === PlasmaCore.Types.Vertical

    readonly property real spacingAtMinSize: Math.floor(Math.max(1, panel.thickness - Kirigami.Units.iconSizes.smallMedium)/2)
    KSvg.FrameSvgItem {
        id: thickPanelSvg
        visible: false
        prefix: 'thick'
        imagePath: root.activePanelBackground
    }
    KSvg.FrameSvgItem {
        id: floatingPanelSvg
        visible: false
        prefix: ['floating', '']
        imagePath: root.activePanelBackground
    }

    readonly property bool rightEdge: containment?.plasmoid?.location === PlasmaCore.Types.RightEdge
    readonly property bool bottomEdge: containment?.plasmoid?.location === PlasmaCore.Types.BottomEdge
    readonly property bool isTahoeBottomDock: !root.verticalPanel && root.bottomEdge && root.floating
    property bool dockWaveEnabled: false
    property real dockPeakScale: 1.45
    property var dockSlots: []
    property real dockHoverProgress: 0.0
    property real dockRawX: -1.0
    property real dockHoverX: -1.0
    property real dockSpreadLeft: 0.0
    property real dockSpreadRight: 0.0
    property real dockMaxRise: 0.0

    readonly property real effectiveDockSpreadLeft: isTahoeBottomDock && dockWaveEnabled
        ? Math.max(0.0, Math.min(dockSpreadLeft, fixedLeftFloatingPadding - 4)) : 0.0
    readonly property real effectiveDockSpreadRight: isTahoeBottomDock && dockWaveEnabled
        ? Math.max(0.0, Math.min(dockSpreadRight, fixedRightFloatingPadding - 4)) : 0.0

    Behavior on dockHoverProgress {
        NumberAnimation {
            duration: 155
            easing.type: Easing.OutCubic
        }
    }

    Behavior on dockHoverX {
        id: dockHoverXBehavior
        enabled: root.dockHoverProgress > 0.02 && root.dockRawX >= 0.0 && root.dockHoverX >= 0.0
        SmoothedAnimation {
            velocity: 2200
        }
    }

    onDockHoverProgressChanged: {
        if (dockHoverProgress <= 0.001 && !dockPointer.hovered) {
            dockRawX = -1.0;
            dockHoverX = -1.0;
        }
        recomputeDockWave();
    }
    onDockHoverXChanged: recomputeDockWave()
    onDockPeakScaleChanged: recomputeDockWave()

    function registerDockSlot(slot) {
        if (!slot || dockSlots.indexOf(slot) >= 0)
            return;
        dockSlots = dockSlots.concat([slot]);
        Qt.callLater(recomputeDockWave);
    }

    function unregisterDockSlot(slot) {
        if (!slot)
            return;
        dockSlots = dockSlots.filter(s => s !== slot);
        Qt.callLater(recomputeDockWave);
    }

    function resetDockWave() {
        dockHoverProgress = 0.0;
    }

    function setDockHoveredAt(xInContainment: real) {
        if (!isTahoeBottomDock || !dockWaveEnabled || !isFinite(xInContainment))
            return;
        if (dockHoverProgress <= 0.02 || dockHoverX < 0.0) {
            dockRawX = xInContainment;
            dockHoverX = xInContainment;
        } else {
            dockRawX = xInContainment;
            dockHoverX = xInContainment;
        }
        dockHoverProgress = 1.0;
    }

    function recomputeDockWave() {
        const slots = dockSlots;
        if (!slots || slots.length === 0)
            return;
        const prog = dockHoverProgress;
        const maxBoost = Math.max(0.0, dockPeakScale - 1.0);
        if (!isTahoeBottomDock || !dockWaveEnabled || prog <= 0.001 || maxBoost <= 0.001 || dockHoverX < -120) {
            for (let i = 0; i < slots.length; ++i) {
                const s = slots[i];
                s.scale = 1.0;
                s.shiftX = 0.0;
                s.liftY = 0.0;
                s.factor = 0.0;
                s.zOrder = 0;
            }
            dockSpreadLeft = 0.0;
            dockSpreadRight = 0.0;
            dockMaxRise = 0.0;
            return;
        }

        const measured = [];
        const dividers = [];
        let widthSum = 0.0;
        for (let i = 0; i < slots.length; ++i) {
            const s = slots[i];
            if (!s || !s.active || !s.anchorItem || s.anchorWidth <= 0) {
                if (s) {
                    s.scale = 1.0;
                    s.shiftX = 0.0;
                    s.liftY = 0.0;
                    s.factor = 0.0;
                    s.zOrder = 0;
                }
                continue;
            }
            const restX = s.anchorItem.mapToItem(containmentParent, s.anchorX, 0).x;
            const w = s.anchorWidth;
            const entry = { slot: s, restLeft: restX, restWidth: w, restCenter: restX + w * 0.5 };
            if (s.isDivider) {
                dividers.push(entry);
            } else {
                measured.push(entry);
                widthSum += w;
            }
        }
        if (measured.length === 0)
            return;

        measured.sort((a, b) => a.restCenter - b.restCenter);
        const avgW = widthSum / measured.length;
        const pitch = avgW + 4.0;
        const reach = Math.max(120.0, pitch * 2.55);

        let running = 0.0;
        let maxRise = 0.0;
        for (let i = 0; i < measured.length; ++i) {
            const m = measured[i];
            const dist = Math.abs(m.restCenter - dockHoverX) / reach;
            const rawWave = dist < 1.0 ? 0.5 * (1.0 + Math.cos(Math.PI * dist)) : 0.0;
            const wave = prog * rawWave;
            const sc = 1.0 + maxBoost * wave;
            const extra = m.restWidth * (sc - 1.0) * 0.88;
            m.wave = wave;
            m.scale = sc;
            m.extra = extra;
            m.prefix = running;
            m.cumCenter = running + extra * 0.5;
            running += extra;
            const h = m.slot.anchorHeight > 0 ? m.slot.anchorHeight : m.restWidth;
            const lift = h * (sc - 1.0) * 0.03;
            m.liftY = lift;
            const rise = h * (sc - 1.0) * 0.86 + lift;
            if (rise > maxRise)
                maxRise = rise;
        }

        function cumAt(xPos) {
            const n = measured.length;
            if (n === 0)
                return 0.0;
            const first = measured[0];
            if (xPos <= first.restCenter) {
                const half = Math.max(1.0, first.restWidth * 0.5);
                const t = Math.max(0.0, Math.min(1.0, (xPos - first.restLeft) / half));
                return first.cumCenter * t;
            }
            for (let i = 0; i < n - 1; ++i) {
                const a = measured[i];
                const b = measured[i + 1];
                if (xPos <= b.restCenter) {
                    const span = Math.max(1.0, b.restCenter - a.restCenter);
                    const t = (xPos - a.restCenter) / span;
                    return a.cumCenter * (1.0 - t) + b.cumCenter * t;
                }
            }
            const last = measured[n - 1];
            const half = Math.max(1.0, last.restWidth * 0.5);
            const t = Math.max(0.0, Math.min(1.0, (xPos - last.restCenter) / half));
            return last.cumCenter * (1.0 - t) + running * t;
        }

        const anchor = cumAt(dockHoverX);
        for (let i = 0; i < measured.length; ++i) {
            const m = measured[i];
            m.slot.scale = m.scale;
            m.slot.factor = m.wave;
            m.slot.shiftX = m.cumCenter - anchor;
            m.slot.liftY = m.liftY;
            m.slot.zOrder = Math.round((m.scale - 1.0) * 100.0);
        }
        for (let i = 0; i < dividers.length; ++i) {
            const d = dividers[i];
            d.slot.scale = 1.0;
            d.slot.factor = 0.0;
            d.slot.liftY = 0.0;
            d.slot.zOrder = 0;
            d.slot.shiftX = cumAt(d.restCenter) - anchor;
        }

        const first = measured[0];
        const last = measured[measured.length - 1];
        const leftShift = -(first.cumCenter - anchor - first.extra * 0.5);
        const rightShift = (last.cumCenter - anchor + last.extra * 0.5);
        dockSpreadLeft = Math.max(0.0, leftShift);
        dockSpreadRight = Math.max(0.0, rightShift);
        dockMaxRise = maxRise;
    }

    readonly property int bottomFloatingPadding: Math.round(fixedBottomFloatingPadding * floatingness)
    readonly property int leftFloatingPadding: Math.round(fixedLeftFloatingPadding * floatingness)
    readonly property int rightFloatingPadding: Math.round(fixedRightFloatingPadding * floatingness)
    readonly property int topFloatingPadding: Math.round(fixedTopFloatingPadding * floatingness)


    // NOTE: Many of the properties in this file are accessed directly in C++ PanelView!
    // If you change these, make sure to also correct the related code in panelview.cpp.
    readonly property int fixedBottomFloatingPadding: floating && (floatingPrefix ? floatingPanelSvg.fixedMargins.bottom : 8)
    readonly property int fixedLeftFloatingPadding: floating ? (isTahoeBottomDock ? 72 : (floatingPrefix ? floatingPanelSvg.fixedMargins.left : 8)) : 0
    readonly property int fixedRightFloatingPadding: floating ? (isTahoeBottomDock ? 72 : (floatingPrefix ? floatingPanelSvg.fixedMargins.right : 8)) : 0
    readonly property int fixedTopFloatingPadding: floating ? (isTahoeBottomDock ? 38 : (floatingPrefix ? floatingPanelSvg.fixedMargins.top : 8)) : 0

    readonly property int topPadding: Math.round(Math.min(thickPanelSvg.fixedMargins.top + Kirigami.Units.smallSpacing, spacingAtMinSize));
    readonly property int bottomPadding: Math.round(Math.min(thickPanelSvg.fixedMargins.bottom + Kirigami.Units.smallSpacing, spacingAtMinSize));
    readonly property int leftPadding: Math.round(Math.min(thickPanelSvg.fixedMargins.left + Kirigami.Units.smallSpacing, spacingAtMinSize));
    readonly property int rightPadding: Math.round(Math.min(thickPanelSvg.fixedMargins.right + Kirigami.Units.smallSpacing, spacingAtMinSize));

    readonly property int minPanelHeight: Math.min(translucentItem.minimumDrawingHeight, Math.max(20, panel.thickness))
    readonly property int minPanelWidth: Math.min(translucentItem.minimumDrawingWidth, Math.max(20, panel.thickness))

    // This value is read from panelview.cpp which needs it to decide which border should be enabled
    property real topShadowMargin: -floatingTranslucentItem.y
    property real leftShadowMargin: -floatingTranslucentItem.x
    property real rightShadowMargin: -(width - floatingTranslucentItem.width - floatingTranslucentItem.x)
    property real bottomShadowMargin: -(height - floatingTranslucentItem.height - floatingTranslucentItem.y)

    property var customPanelMask: null
    property bool useCustomPanelMask: false
    property var panelMask: root.useCustomPanelMask && root.customPanelMask ? root.customPanelMask : (floatingness === 0 ? (panelOpacity === 1 ? opaqueItem.mask : translucentItem.mask) : (panelOpacity === 1 ? floatingOpaqueItem.mask : floatingTranslucentItem.mask))

    // The point is read from panelview.cpp and is used as an offset for the mask
    readonly property point floatingTranslucentItemOffset: Qt.point(floatingTranslucentItem.x, floatingTranslucentItem.y)

    TaskManager.VirtualDesktopInfo {
        id: virtualDesktopInfo
    }

    TaskManager.ActivityInfo {
        id: activityInfo
    }

    // We need to have a little gap between the raw visibleWindowsModel count
    // and actually determining if a window is touching.
    // This is because certain dialog windows start off with a position of (screenwidth/2, screenheight/2)
    // and they register as "touching" in the split-second before KWin can place them correctly.
    // This avoids the panel flashing if it is auto-hide etc and such a window is shown.
    // Examples of such windows: properties of a file on desktop, or portal "open with" dialog
    property bool touchingWindow: false
    property bool touchingWindowDirect: visibleWindowsModel.count > 0
    property bool showingDesktop: KWindowSystem.showingDesktop
    Timer {
        id: touchingWindowDebounceTimer
        interval: 10  // ms, I find that this value is enough while not causing unresponsiveness while dragging windows close
        onTriggered: root.touchingWindow = !KWindowSystem.showingDesktop && root.touchingWindowDirect
    }
    onTouchingWindowDirectChanged: touchingWindowDebounceTimer.start()
    onShowingDesktopChanged: touchingWindowDebounceTimer.start()

    TaskManager.TasksModel {
        id: visibleWindowsModel
        filterByCurrentVirtualDesktop: true
        filterByActivity: true
        filterByScreen: false
        filterByRegion: TaskManager.RegionFilterMode.Intersect
        filterHidden: true
        filterMinimized: true

        screenGeometry: panel.screenGeometry
        activity: activityInfo.currentActivity

        groupMode: TaskManager.TasksModel.GroupDisabled

        Binding on regionGeometry {
            delayed: true
            value: panel.width, panel.height, panel.x, panel.y, panel.dogdeGeometryByDistance(panel.visibilityMode === Panel.Global.DodgeWindows ? -1 : 1) // +1 is for overlap detection, -1 is for snapping to panel
        }
    }

    Connections {
        target: root.containment?.plasmoid ?? null
        function onActivated() {
            if (root.containment.plasmoid.status === PlasmaCore.Types.AcceptingInputStatus) {
                root.containment.plasmoid.status = PlasmaCore.Types.PassiveStatus;
            } else {
                root.containment.plasmoid.status = PlasmaCore.Types.AcceptingInputStatus;
            }
        }
    }

    // Floatingness is a value in [0, 1] that's multiplied to the floating margin; 0: not floating, 1: floating, between 0 and 1: animation between the two states
    readonly property int floatingnessAnimationDuration: Kirigami.Units.longDuration
    property double floatingnessTarget: 0.0 // The animation is handled in panelview.cpp for efficiency
    property double floatingness: 0.0

    // PanelOpacity is a value in [0, 1] that's used as the opacity of the opaque elements over the transparent ones; values between 0 and 1 are used for animations
    property double panelOpacity
    Behavior on panelOpacity {
        NumberAnimation {
            duration: Kirigami.Units.longDuration
            easing.type: Easing.OutCubic
        }
    }

    KSvg.FrameSvgItem {
        id: translucentItem
        visible: root.floatingness === 0 && root.panelOpacity !== 1
        enabledBorders: panel.enabledBorders
        anchors.fill: floatingTranslucentItem
        imagePath: containment?.plasmoid?.backgroundHints === PlasmaCore.Types.NoBackground ? "" : root.activePanelBackground
    }
    KSvg.FrameSvgItem {
        id: floatingTranslucentItem
        visible: root.floatingness !== 0 && root.panelOpacity !== 1
        x: root.rightEdge ? root.fixedLeftFloatingPadding + root.fixedRightFloatingPadding * (1 - root.floatingness) : root.leftFloatingPadding
        y: root.bottomEdge ? root.fixedTopFloatingPadding + root.fixedBottomFloatingPadding * (1 - root.floatingness) : root.topFloatingPadding
        width: root.verticalPanel ? panel.thickness : parent.width - root.leftFloatingPadding - root.rightFloatingPadding
        height: root.verticalPanel ? parent.height - root.topFloatingPadding - root.bottomFloatingPadding : panel.thickness

        imagePath: containment?.plasmoid?.backgroundHints === PlasmaCore.Types.NoBackground ? "" : root.activePanelBackground
    }
    KSvg.FrameSvgItem {
        id: floatingOpaqueItem
        visible: root.floatingness !== 0 && root.panelOpacity !== 0
        opacity: root.panelOpacity
        anchors.fill: floatingTranslucentItem
        imagePath: containment?.plasmoid?.backgroundHints === PlasmaCore.Types.NoBackground ? "" : root.activeSolidPanelBackground
    }
    KSvg.FrameSvgItem {
        id: opaqueItem
        visible: root.panelOpacity !== 0 && root.floatingness === 0
        opacity: root.panelOpacity
        enabledBorders: panel.enabledBorders
        anchors.fill: floatingTranslucentItem
        imagePath: containment?.plasmoid?.backgroundHints === PlasmaCore.Types.NoBackground ? "" : root.activeSolidPanelBackground
    }

    Keys.onEscapePressed: {
        root.parent.focus = false
    }

    property bool isOpaque: panel.opacityMode === Panel.Global.Opaque
    property bool isTransparent: panel.opacityMode === Panel.Global.Translucent
    property bool isAdaptive: panel.opacityMode === Panel.Global.Adaptive
    property bool floating: panel.floating
    property bool hasCompositing: KWindowSystem.isPlatformX11 ? KX11Extras.compositingActive : true
    property var stateTriggers: [floating, touchingWindow, isOpaque, isAdaptive, isTransparent, hasCompositing, containment, panel.floatingApplets]
    onStateTriggersChanged: {
        let opaqueApplets = false
        let floatingApplets = false
        if ((!floating || touchingWindow) && (isOpaque || (touchingWindow && isAdaptive))) {
            panelOpacity = 1
            opaqueApplets = true
            floatingnessTarget = 0
            floatingApplets = (panel.floatingApplets && !floating)
        } else if ((!floating || touchingWindow) && (isTransparent || (!touchingWindow && isAdaptive))) {
            panelOpacity = 0
            floatingnessTarget = 0
            floatingApplets = (panel.floatingApplets && !floating)
        } else if ((floating && !touchingWindow) && (isTransparent || isAdaptive)) {
            panelOpacity = 0
            floatingnessTarget = 1
            floatingApplets = true
        } else if (floating && !touchingWindow && isOpaque) {
            panelOpacity = 1
            opaqueApplets = true
            floatingnessTarget = 1
            floatingApplets = true
        }

        // Exceptions: panels with not NormalPanel visibilityMode
        // should never de-float, and we should not have transparent
        // panels when on X11 with compositing not active.
        if (panel.visibilityMode != Panel.Global.NormalPanel && floating) {
            floatingnessTarget = 1
            floatingApplets = true
        }
        if (root.isTahoeBottomDock) {
            panelOpacity = 0
            opaqueApplets = false
            floatingnessTarget = 1
            floatingApplets = true
        }
        if (!KWindowSystem.isPlatformWayland && !KX11Extras.compositingActive) {
            opaqueApplets = false
            panelOpacity = 0
        }

        // Not using panelOpacity to check as it has a NumberAnimation, and it will thus
        // be still read as the initial value here, before the animation starts.
        if (containment) {
            if (opaqueApplets) {
                containment.plasmoid.containmentDisplayHints |= PlasmaCore.Types.ContainmentPrefersOpaqueBackground
            } else {
                containment.plasmoid.containmentDisplayHints &= ~PlasmaCore.Types.ContainmentPrefersOpaqueBackground
            }
            if (floatingApplets) {
                containment.plasmoid.containmentDisplayHints |= PlasmaCore.Types.ContainmentPrefersFloatingApplets
            } else {
                containment.plasmoid.containmentDisplayHints &= ~PlasmaCore.Types.ContainmentPrefersFloatingApplets
            }
        }
    }

    function adjustPrefix() {
        if (!containment) {
            return "";
        }
        var pre;
        switch (containment.plasmoid.location) {
        case PlasmaCore.Types.LeftEdge:
            pre = "west";
            break;
        case PlasmaCore.Types.TopEdge:
            pre = "north";
            break;
        case PlasmaCore.Types.RightEdge:
            pre = "east";
            break;
        case PlasmaCore.Types.BottomEdge:
            pre = "south";
            break;
        default:
            pre = "";
            break;
        }
        translucentItem.prefix = opaqueItem.prefix = floatingTranslucentItem.prefix = floatingOpaqueItem.prefix = [pre, ""];
    }

    onContainmentChanged: {
        if (!containment) {
            return;
        }
        containment.parent = containmentParent;
        containment.visible = true;
        containment.anchors.fill = containmentParent;
        containment.plasmoid.locationChanged.connect(adjustPrefix);
        adjustPrefix();
    }

    Binding {
        target: panel
        property: "length"
        when: containment
        value: {
            if (!containment) {
                return;
            }
            if (root.verticalPanel) {
                if (containment.Layout.fillHeight) {
                    if (panel.lengthMode == Panel.Global.Custom) {
                        return panel.maximumHeight
                    } else {
                        return panel.screenGeometry.height
                    }
                }
                return containment.Layout.preferredHeight
            } else {
                if (containment.Layout.fillWidth) {
                    if (panel.lengthMode == Panel.Global.Custom) {
                        return panel.maximumWidth
                    } else {
                        return panel.screenGeometry.width
                    }
                }
                return containment.Layout.preferredWidth
            }
        }
        restoreMode: Binding.RestoreBinding
    }

    Binding {
        target: panel
        property: "backgroundHints"
        when: containment
        value: {
            if (!containment) {
                return;
            }

            return containment.plasmoid.backgroundHints;
        }
        restoreMode: Binding.RestoreBinding
    }

    KSvg.FrameSvgItem {

        Accessible.name: i18nc("@info:whatsthis Accessible name", "Panel Focus Indicator")

        x: root.verticalPanel || !panel.activeFocusItem
            ? translucentItem.x
            : Math.max(panel.activeFocusItem.Kirigami.ScenePosition.x, panel.activeFocusItem.Kirigami.ScenePosition.x)
        y: root.verticalPanel && panel.activeFocusItem
            ? Math.max(panel.activeFocusItem.Kirigami.ScenePosition.y, panel.activeFocusItem.Kirigami.ScenePosition.y)
            : translucentItem.y

        width: panel.activeFocusItem
            ? (root.verticalPanel ? translucentItem.width : Math.min(panel.activeFocusItem.width, panel.activeFocusItem.width))
            : 0
        height: panel.activeFocusItem
            ? (root.verticalPanel ?  Math.min(panel.activeFocusItem.height, panel.activeFocusItem.height) : translucentItem.height)
            : 0

        visible: panel.active && panel.activeFocusItem

        imagePath: "widgets/tabbar"
        prefix: {
            if (!root.containment) {
                return "";
            }
            var prefix = ""
            switch (root.containment.plasmoid.location) {
                case PlasmaCore.Types.LeftEdge:
                    prefix = "west-active-tab";
                    break;
                case PlasmaCore.Types.TopEdge:
                    prefix = "north-active-tab";
                    break;
                case PlasmaCore.Types.RightEdge:
                    prefix = "east-active-tab";
                    break;
                default:
                    prefix = "south-active-tab";
            }
            if (!hasElementPrefix(prefix)) {
                prefix = "active-tab";
            }
            return prefix;
        }
    }
    Item {
        id: containmentParent
        anchors.centerIn: root.isOpaque ? floatingOpaqueItem : floatingTranslucentItem
        width: root.verticalPanel ? panel.thickness : root.width - root.fixedLeftFloatingPadding - root.fixedRightFloatingPadding
        height: root.verticalPanel ? root.height - root.fixedBottomFloatingPadding - root.fixedTopFloatingPadding : panel.thickness

        HoverHandler {
            id: dockPointer
            enabled: root.isTahoeBottomDock && root.dockWaveEnabled
            onHoveredChanged: {
                if (!hovered)
                    root.resetDockWave();
            }
        }
    }
}
