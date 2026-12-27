// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// Modified by: Aayan Singh (2026-12-21)
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.

// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Support
import org.kde.plasma.plasmoid

// Hold & drag left/right to reorder a standalone top-bar icon; drag away from the bar to remove it.
// Uses global coordinates so moving the visual transform never feeds back into mouse.x (zero jitter).
MouseArea {
    id: handler
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton
    preventStealing: true
    enabled: Plasmoid.location === PlasmaCore.Types.TopEdge

    property Item targetButton: parent
    signal clickedAction()

    property bool dragging: false
    property bool removing: false
    property real startGlobalX: 0
    property real startGlobalY: 0
    property real offsetX: 0
    property real baseZ: 0
    property real animatedOffsetX: 0

    NumberAnimation {
        id: settleAnim
        target: handler
        property: "animatedOffsetX"
        to: 0
        duration: 160
        easing.type: Easing.OutCubic
    }

    readonly property Item _dragTarget: targetButton
    property Translate _slideTransform: Translate { x: handler.dragging && !handler.removing ? handler.offsetX : handler.animatedOffsetX }

    Component.onCompleted: {
        if (targetButton) {
            baseZ = targetButton.z;
            targetButton.transform = [handler._slideTransform];
        }
    }
    onTargetButtonChanged: {
        if (targetButton) {
            baseZ = targetButton.z;
            targetButton.transform = [handler._slideTransform];
        }
    }

    cursorShape: dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor

    Support.DataSource {
        id: panelCmd
        engine: "executable"
        onNewData: (src, _data) => disconnectSource(src)
        function runScript(js): void {
            const safe = js.replace(/'/g, "'\\''");
            connectSource("sh -c 'qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \"" + safe.replace(/"/g, '\\"') + "\" >/dev/null 2>&1 || qdbus org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \"" + safe.replace(/"/g, '\\"') + "\" >/dev/null 2>&1'");
        }
    }

    function updateVisuals(): void {
        if (!targetButton) return;
        targetButton.opacity = removing ? 0.42 : 1.0;
        targetButton.z = dragging ? 100 : baseZ;
    }

    function removeSelf(): void {
        const removeAction = Plasmoid.internalAction("remove");
        if (removeAction && removeAction.enabled) {
            removeAction.trigger();
            return;
        }
        const wid = Plasmoid.id;
        panelCmd.runScript(
            "for (const p of panels()) { if (p.location !== 'top') continue; const w = p.widgetById(" + wid + "); if (w) { w.remove(); break; } }"
        );
    }

    function moveSelfByDelta(dx: real): void {
        const wid = Plasmoid.id;
        const unit = Math.max(28, width || 30);
        const steps = Math.round(dx / unit);
        if (steps === 0) return;
        panelCmd.runScript(
            "for (const p of panels()) { if (p.location !== 'top') continue; const ws = p.widgets(); const w = p.widgetById(" + wid + "); if (!w) continue; let minIdx = 0; let maxIdx = ws.length - 1; for (const x of ws) { if (x.type === 'org.kde.plasma.panelspacer' && x.index < w.index && minIdx < x.index + 1) minIdx = x.index + 1; if (x.type === 'org.kde.plasma.digitalclock' && x.index - 1 < maxIdx) maxIdx = x.index - 1; } if (minIdx > maxIdx) { minIdx = 0; maxIdx = ws.length - 1; } const target = Math.max(minIdx, Math.min(maxIdx, w.index + (" + steps + "))); if (target !== w.index) w.index = target; break; }"
        );
    }

    onPressed: mouse => {
        const g = handler.mapToGlobal(mouse.x, mouse.y);
        startGlobalX = g.x;
        startGlobalY = g.y;
        offsetX = 0;
        dragging = false;
        removing = false;
        updateVisuals();
    }

    onPositionChanged: mouse => {
        if (!(mouse.buttons & Qt.LeftButton)) return;
        const g = handler.mapToGlobal(mouse.x, mouse.y);
        const dx = g.x - startGlobalX;
        const dy = g.y - startGlobalY;
        if (!dragging && Math.hypot(dx, dy) >= 7) {
            dragging = true;
        }
        if (dragging) {
            offsetX = dx;
            removing = Math.abs(dy) > Math.max(28, height * 0.9);
            updateVisuals();
        }
    }

    onReleased: {
        const wasDragging = dragging;
        const shouldRemove = removing;
        const finalDx = offsetX;
        dragging = false;
        removing = false;
        offsetX = 0;
        if (shouldRemove) {
            animatedOffsetX = 0;
            updateVisuals();
            removeSelf();
        } else if (wasDragging) {
            const unit = Math.max(28, width || 30);
            const steps = Math.round(finalDx / unit);
            settleAnim.from = finalDx - steps * unit;
            animatedOffsetX = settleAnim.from;
            updateVisuals();
            settleAnim.restart();
            moveSelfByDelta(finalDx);
        } else {
            animatedOffsetX = 0;
            updateVisuals();
            handler.clickedAction();
        }
    }

    onCanceled: {
        dragging = false;
        removing = false;
        offsetX = 0;
        animatedOffsetX = 0;
        updateVisuals();
    }
}
