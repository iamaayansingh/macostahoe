// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// Modified by: Aayan Singh (2026-12-22)
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.

// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library

var CATEGORIES = [
    { id: "all",       label: "All Widgets", icon: "view-grid-symbolic",            color: "#5e6472" },
    { id: "batteries", label: "Batteries",   icon: "battery",                       color: "#30d158" },
    { id: "clock",     label: "Clock",       icon: "preferences-system-time",       color: "#1c1c1e" },
    { id: "world",     label: "World Clock", icon: "globe",                         color: "#007aff" },
    { id: "calendar",  label: "Calendar",    icon: "view-calendar",                 color: "#ff3b30" },
    { id: "music",     label: "Music",       icon: "media-playback-start-symbolic", color: "#ff2d55" },
    { id: "weather",   label: "Weather",     icon: "weather-few-clouds",            color: "#0a84ff" },
    { id: "timer",     label: "Timer",       icon: "chronometer",                   color: "#ff9500" },
    { id: "photos",    label: "Photos",      icon: "image-x-generic",               color: "#32ade6" },
    { id: "reminders", label: "Reminders",   icon: "view-list-symbolic",            color: "#ff3b30" }
];

// All macOS Tahoe Liquid KDE widgets matching Liquid KDE Settings -> Widgets + Batteries.
var CATALOG = [
    { id: "clock-analog",     plugin: "com.jaxparrow07.macoswidgets.clock-analog",     name: "Analog Clock",        subtitle: "Clock",            category: "clock",     size: "small", keywords: "analog clock time watch" },
    { id: "clock-analog-2",   plugin: "com.jaxparrow07.macoswidgets.clock-analog-2",   name: "Analog Clock II",     subtitle: "Clock",            category: "clock",     size: "small", keywords: "analog clock 2 minimal time" },
    { id: "clock-analog-3",   plugin: "com.jaxparrow07.macoswidgets.clock-analog-3",   name: "Analog Clock III",    subtitle: "Clock",            category: "clock",     size: "small", keywords: "analog clock 3 bold time" },
    { id: "clock-glass-text", plugin: "com.jaxparrow07.macoswidgets.clock-glass-text", name: "Glass Text Clock",    subtitle: "Clock",            category: "clock",     size: "small", keywords: "glass text clock digital liquid" },
    { id: "clock-square",     plugin: "com.jaxparrow07.macoswidgets.clock-square",     name: "Digital Clock",       subtitle: "Clock",            category: "clock",     size: "small", keywords: "digital clock square time" },
    { id: "city-1",           plugin: "com.jaxparrow07.macoswidgets.city-1",           name: "World Clock I",       subtitle: "World Clock",      category: "world",     size: "small", keywords: "world clock city timezone 1" },
    { id: "city-2",           plugin: "com.jaxparrow07.macoswidgets.city-2",           name: "World Clock II",      subtitle: "World Clock",      category: "world",     size: "small", keywords: "world clock city timezone 2" },
    { id: "city-3",           plugin: "com.jaxparrow07.macoswidgets.city-3",           name: "World Clock III",     subtitle: "World Clock",      category: "world",     size: "small", keywords: "world clock city timezone 3" },
    { id: "city-digital",     plugin: "com.jaxparrow07.macoswidgets.city-digital",     name: "Digital World Clock", subtitle: "World Clock",      category: "world",     size: "small", keywords: "digital world clock city timezone" },
    { id: "calendar",         plugin: "com.jaxparrow07.macoswidgets.calendar",         name: "Calendar",            subtitle: "Calendar",         category: "calendar",  size: "small", keywords: "calendar date month today events" },
    { id: "music",            plugin: "com.jaxparrow07.macoswidgets.music",            name: "Music",               subtitle: "Music",            category: "music",     size: "small", keywords: "now playing music audio media player spotify" },
    { id: "weather",          plugin: "com.jaxparrow07.macoswidgets.weather",          name: "Weather",             subtitle: "Weather",          category: "weather",   size: "small", keywords: "weather temperature forecast sun cloud rain" },
    { id: "timer",            plugin: "com.jaxparrow07.macoswidgets.timer",            name: "Timer",               subtitle: "Timer",            category: "timer",     size: "small", keywords: "timer countdown alarm focus stopwatch" },
    { id: "photos",           plugin: "com.jaxparrow07.macoswidgets.photos",           name: "Photos",              subtitle: "Photos",           category: "photos",    size: "small", keywords: "photos pictures gallery image" },
    { id: "batteries-small",  plugin: "org.kde.mac-tahoe-liquid-kde.batteries-small",  name: "Batteries (Small)",   subtitle: "Batteries",        category: "batteries", size: "small", keywords: "battery batteries 4 devices laptop phone adb bluetooth" },
    { id: "batteries-medium", plugin: "org.kde.mac-tahoe-liquid-kde.batteries-medium", name: "Batteries (Medium)",  subtitle: "Batteries",        category: "batteries", size: "wide",  keywords: "battery batteries 4 devices laptop phone adb bluetooth" },
    { id: "batteries-large",  plugin: "org.kde.mac-tahoe-liquid-kde.batteries-large",  name: "Batteries (Large)",   subtitle: "Batteries",        category: "batteries", size: "large", keywords: "battery batteries list devices laptop phone adb bluetooth" },
    { id: "reminders",        plugin: "org.kde.mac-tahoe-liquid-kde.reminders",        name: "Reminders",           subtitle: "Reminders",        category: "reminders", size: "wide",  keywords: "reminders tasks todo checklist tick list" }
];

var COLS = 2;
var MAX_ROWS = 40;
var CELL_W = 192;
var CELL_H = 192;
var GAP = 16;

function desktopCellSize(screenHeight) {
    var h = (typeof screenHeight === "number" && screenHeight > 200) ? screenHeight : 768;
    var requested = Math.min(208, Math.max(160, Math.floor((h - 188) / 3)));
    return Math.round(requested / GAP) * GAP;
}

function panelContentWidth(screenHeight) {
    var sz = desktopCellSize(screenHeight);
    return Math.max(364, COLS * sz + (COLS - 1) * GAP);
}

function entryById(id) {
    for (var i = 0; i < CATALOG.length; i++) {
        if (CATALOG[i].id === id) return CATALOG[i];
    }
    return null;
}

function idForPlugin(pluginName) {
    if (!pluginName || typeof pluginName !== "string") return "";
    for (var i = 0; i < CATALOG.length; i++) {
        if (CATALOG[i].plugin === pluginName) return CATALOG[i].id;
    }
    return "";
}

function spanFor(id) {
    var entry = entryById(id);
    var sz = entry ? entry.size : "small";
    if (sz === "large") return { w: 2, h: 2, size: "large" };
    if (sz === "wide") return { w: 2, h: 1, size: "wide" };
    return { w: 1, h: 1, size: "small" };
}

function exactDesktopSize(id, cellSize) {
    var sz = (typeof cellSize === "number" && cellSize > 0) ? cellSize : CELL_W;
    if (id === "batteries-small") return { width: 172, height: 172 };
    if (id === "batteries-medium") return { width: 364, height: 162 };
    if (id === "batteries-large") return { width: 364, height: 356 };
    if (id === "reminders") return { width: 364, height: 162 };
    return { width: sz, height: sz };
}

function pixelRectFor(item, cellSize) {
    var sz = (typeof cellSize === "number" && cellSize > 0) ? cellSize : CELL_W;
    var sp = spanFor(item.id);
    var row = (typeof item.row === "number") ? item.row : 0;
    var col = (typeof item.col === "number") ? item.col : 0;
    var slotW = sp.w * sz + (sp.w - 1) * GAP;
    var slotH = sp.h * sz + (sp.h - 1) * GAP;
    var exact = exactDesktopSize(item.id, sz);
    return {
        x: col * (sz + GAP) + Math.round((slotW - exact.width) / 2),
        y: row * (sz + GAP),
        width: exact.width,
        height: exact.height,
        slotHeight: Math.max(exact.height, sp.h === 2 ? slotH : exact.height)
    };
}

function _rectsOverlap(r1, c1, w1, h1, r2, c2, w2, h2) {
    return c1 < c2 + w2 && c1 + w1 > c2 && r1 < r2 + h2 && r1 + h1 > r2;
}

function cloneItems(items) {
    var out = [];
    for (var i = 0; i < (items || []).length; i++) {
        var it = items[i];
        out.push({ uid: it.uid, id: it.id, row: it.row, col: it.col });
    }
    return out;
}

function findByUid(items, uid) {
    for (var i = 0; i < (items || []).length; i++) {
        if (items[i].uid === uid) return items[i];
    }
    return null;
}

function canPlace(items, row, col, w, h, ignoreUid) {
    if (row < 0 || col < 0 || row + h > MAX_ROWS || col + w > COLS) return false;
    for (var i = 0; i < items.length; i++) {
        var it = items[i];
        if (it.uid === ignoreUid) continue;
        var sp = spanFor(it.id);
        if (_rectsOverlap(row, col, w, h, it.row, it.col, sp.w, sp.h)) return false;
    }
    return true;
}

function findSlot(items, w, h, preferRow, preferCol, ignoreUid) {
    var pr = (typeof preferRow === "number" && preferRow >= 0) ? Math.min(MAX_ROWS - h, preferRow) : 0;
    var pc = (typeof preferCol === "number" && preferCol >= 0) ? Math.min(COLS - w, preferCol) : 0;
    if (typeof preferRow === "number" && canPlace(items, pr, pc, w, h, ignoreUid)) {
        return { row: pr, col: pc };
    }
    var best = null;
    var bestScore = 1e9;
    for (var r = 0; r <= MAX_ROWS - h; r++) {
        for (var c = 0; c <= COLS - w; c++) {
            if (!canPlace(items, r, c, w, h, ignoreUid)) continue;
            var dist = (typeof preferRow === "number")
                ? (Math.abs(r - pr) * 3 + Math.abs(c - pc) + r * 0.05)
                : (r * 10 + c);
            if (dist < bestScore) {
                bestScore = dist;
                best = { row: r, col: c };
            }
        }
    }
    return best;
}

function parseWidgets(raw) {
    if (!raw || typeof raw !== "string" || raw.trim() === "") return [];
    try {
        var arr = JSON.parse(raw);
        if (!Array.isArray(arr)) return [];
        var placed = [];
        var pending = [];
        for (var i = 0; i < arr.length; i++) {
            var it = arr[i];
            if (!it || typeof it.id !== "string") continue;
            var mappedId = it.id === "clock" ? "clock-analog" : it.id;
            if (!entryById(mappedId)) continue;
            var uid = (typeof it.uid === "string" && it.uid.length > 0) ? it.uid : (mappedId + "_" + i);
            var sp = spanFor(mappedId);
            var hasPos = (typeof it.row === "number" && typeof it.col === "number" && it.row >= 0 && it.col >= 0);
            if (hasPos) {
                var rr = Math.floor(it.row);
                var cc = Math.max(0, Math.min(COLS - sp.w, Math.floor(it.col)));
                if (canPlace(placed, rr, cc, sp.w, sp.h, "")) {
                    placed.push({ uid: uid, id: mappedId, row: rr, col: cc });
                    continue;
                }
            }
            pending.push({ uid: uid, id: mappedId, sp: sp });
        }
        for (var j = 0; j < pending.length; j++) {
            var p = pending[j];
            var slot = findSlot(placed, p.sp.w, p.sp.h, null, null, "");
            if (slot) placed.push({ uid: p.uid, id: p.id, row: slot.row, col: slot.col });
        }
        return placed;
    } catch (e) {
        return [];
    }
}

function serializeWidgets(items) {
    return JSON.stringify(items || []);
}

function addWidget(items, id, preferRow, preferCol) {
    if (!entryById(id)) return items;
    var next = cloneItems(items);
    var sp = spanFor(id);
    var uid = id + "_" + Date.now() + "_" + Math.floor(Math.random() * 1000);
    if (typeof preferRow === "number" && typeof preferCol === "number") {
        var tr = Math.max(0, Math.min(MAX_ROWS - sp.h, Math.round(preferRow)));
        var tc = Math.max(0, Math.min(COLS - sp.w, Math.round(preferCol)));
        next.push({ uid: uid, id: id, row: tr, col: tc });
        return moveWithBump(next, uid, tr, tc);
    }
    var slot = findSlot(next, sp.w, sp.h, null, null, "");
    if (!slot) return items;
    next.push({ uid: uid, id: id, row: slot.row, col: slot.col });
    return next;
}

function removeWidget(items, uid) {
    var out = [];
    for (var i = 0; i < (items || []).length; i++) {
        if (items[i].uid !== uid) {
            out.push({ uid: items[i].uid, id: items[i].id, row: items[i].row, col: items[i].col });
        }
    }
    return out;
}

function moveWithBump(items, uid, targetRow, targetCol) {
    var existing = findByUid(items, uid);
    if (!existing) return items;
    var sp = spanFor(existing.id);
    var tr = Math.max(0, Math.min(MAX_ROWS - sp.h, Math.round(targetRow)));
    var tc = Math.max(0, Math.min(COLS - sp.w, Math.round(targetCol)));
    if (canPlace(items, tr, tc, sp.w, sp.h, uid)) {
        var direct = removeWidget(items, uid);
        direct.push({ uid: existing.uid, id: existing.id, row: tr, col: tc });
        return direct;
    }
    var placed = [{ uid: existing.uid, id: existing.id, row: tr, col: tc }];
    var displaced = [];
    for (var i = 0; i < items.length; i++) {
        var it = items[i];
        if (it.uid === uid) continue;
        var isp = spanFor(it.id);
        if (_rectsOverlap(tr, tc, sp.w, sp.h, it.row, it.col, isp.w, isp.h)) {
            displaced.push({ uid: it.uid, id: it.id, row: it.row, col: it.col });
        } else {
            placed.push({ uid: it.uid, id: it.id, row: it.row, col: it.col });
        }
    }
    for (var j = 0; j < displaced.length; j++) {
        var d = displaced[j];
        var dsp = spanFor(d.id);
        var slot = findSlot(placed, dsp.w, dsp.h, existing.row, existing.col, "");
        if (!slot) return items;
        placed.push({ uid: d.uid, id: d.id, row: slot.row, col: slot.col });
    }
    return placed;
}

function alignWidget(items, uid, col) {
    var existing = findByUid(items, uid);
    if (!existing) return items;
    return moveWithBump(items, uid, existing.row, col);
}

function stepWidget(items, uid, dr, dc) {
    var existing = findByUid(items, uid);
    if (!existing) return items;
    return moveWithBump(items, uid, existing.row + dr, existing.col + dc);
}

function compactWidgets(items) {
    var ordered = cloneItems(items);
    ordered.sort(function(a, b) {
        return (a.row - b.row) || (a.col - b.col);
    });
    var placed = [];
    for (var i = 0; i < ordered.length; i++) {
        var it = ordered[i];
        var sp = spanFor(it.id);
        var slot = findSlot(placed, sp.w, sp.h, null, null, "");
        if (slot) placed.push({ uid: it.uid, id: it.id, row: slot.row, col: slot.col });
    }
    return placed;
}

function totalHeight(items, cellSize) {
    var maxB = 0;
    for (var i = 0; i < (items || []).length; i++) {
        var r = pixelRectFor(items[i], cellSize);
        if (r.y + r.height > maxB) maxB = r.y + r.height;
    }
    return maxB;
}
