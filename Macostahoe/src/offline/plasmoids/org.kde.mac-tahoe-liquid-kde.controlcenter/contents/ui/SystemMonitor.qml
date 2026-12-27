// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// Modified by: Aayan Singh (2026-12-21)
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.

// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import org.kde.plasma.plasma5support as Support

Item {
    id: monitor
    visible: false
    property bool active: true
    property int intervalMs: 2000

    property int cpuPercent: 0
    property real ramUsedGb: 0.0
    property real ramTotalGb: 0.0
    property int ramPercent: 0
    property real _prevTotal: 0
    property real _prevIdle: 0
    property bool _hasSample: false

    readonly property string ramLabel: ramTotalGb > 0
        ? ramUsedGb.toFixed(1) + "/" + ramTotalGb.toFixed(1) + " GB"
        : "—/— GB"
    readonly property string ramShortLabel: ramTotalGb > 0
        ? ramUsedGb.toFixed(1) + "/" + ramTotalGb.toFixed(0) + "G"
        : "—/—G"

    function readoutFor(controlId): string {
        if (controlId === "cpu") return "CPU " + cpuPercent + "%";
        if (controlId === "ram") return ramShortLabel;
        return "CPU " + cpuPercent + "% · " + ramShortLabel;
    }

    readonly property string _cmd: "head -n 1 /proc/stat; grep -E '^(MemTotal|MemAvailable):' /proc/meminfo"

    function poll(): void {
        if (!monitor.active) return;
        source.connectSource(monitor._cmd);
    }

    function parse(text): void {
        const lines = String(text || "").split("\n");
        let memTotalKb = 0;
        let memAvailKb = 0;
        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i].trim();
            if (line.startsWith("cpu ")) {
                const parts = line.split(/\s+/).slice(1).map(Number);
                if (parts.length >= 4 && parts.every(n => isFinite(n))) {
                    const idle = parts[3] + (parts[4] || 0);
                    let total = 0;
                    for (let j = 0; j < parts.length; ++j) total += parts[j];
                    if (monitor._hasSample && total > monitor._prevTotal) {
                        const dTotal = total - monitor._prevTotal;
                        const dIdle = Math.max(0, idle - monitor._prevIdle);
                        const usage = Math.round((1 - dIdle / dTotal) * 100);
                        monitor.cpuPercent = Math.max(0, Math.min(100, usage));
                    }
                    monitor._prevTotal = total;
                    monitor._prevIdle = idle;
                    monitor._hasSample = true;
                }
            } else if (line.startsWith("MemTotal:")) {
                const m = line.match(/(\d+)/);
                if (m) memTotalKb = Number(m[1]);
            } else if (line.startsWith("MemAvailable:")) {
                const m = line.match(/(\d+)/);
                if (m) memAvailKb = Number(m[1]);
            }
        }
        if (memTotalKb > 0) {
            const usedKb = Math.max(0, memTotalKb - memAvailKb);
            monitor.ramTotalGb = memTotalKb / (1024 * 1024);
            monitor.ramUsedGb = usedKb / (1024 * 1024);
            monitor.ramPercent = Math.max(0, Math.min(100, Math.round((usedKb / memTotalKb) * 100)));
        }
    }

    Support.DataSource {
        id: source
        engine: "executable"
        onNewData: (src, data) => {
            source.disconnectSource(src);
            if (data && data.stdout) monitor.parse(data.stdout);
        }
    }

    Timer {
        interval: monitor.intervalMs
        running: monitor.active
        repeat: true
        triggeredOnStart: true
        onTriggered: monitor.poll()
    }

    onActiveChanged: if (active) poll()
}
