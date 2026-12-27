// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// Modified by: Aayan Singh (2026-12-21)
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.

// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import "../../../org.kde.mac-tahoe-liquid-kde.batteries/contents/ui" as Shared
import "../../../org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui" as Settings

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Settings.SettingsEntry { id: settingsEntry; widgetId: Plasmoid.id; section: "desktop_widget" }
    PlasmaCore.Action {
        id: refreshAction
        text: i18n("Refresh Batteries")
        icon.name: "view-refresh"
        onTriggered: if (root.fullRepresentationItem?.refreshDevices) root.fullRepresentationItem.refreshDevices()
    }
    Plasmoid.hasConfigurationInterface: !settingsEntry.available
    Plasmoid.contextualActions: [refreshAction, settingsEntry]
    preferredRepresentation: fullRepresentation

    fullRepresentation: Item {
        readonly property int fw: 364
        readonly property int fh: 162
        function refreshDevices(): void { view.refreshDevices(); }
        implicitWidth: fw
        implicitHeight: fh
        Layout.minimumWidth: fw
        Layout.preferredWidth: fw
        Layout.maximumWidth: fw
        Layout.minimumHeight: fh
        Layout.preferredHeight: fh
        Layout.maximumHeight: fh
        Shared.BatteriesWidget {
            id: view
            anchors.centerIn: parent
            variant: "medium"
        }
    }
}
