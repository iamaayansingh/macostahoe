# COPYRIGHT AND PROVENANCE NOTICE
# Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
# Project fork: https://github.com/iamaayansingh/macostahoe
# SPDX-License-Identifier: GPL-3.0-or-later

"""Dynamic installation audit and targeted repair against the main Tahoe profile."""

from __future__ import annotations

import json
import os
import re
import shutil
from dataclasses import dataclass, field
from pathlib import Path

from desktop_widget_settings import plugin_id_for
from distro import (
    Qt6PathsMissing,
    is_debian_family,
    package_installed,
    qt6_plugins_dir,
    qt6_qml_dir,
)
from installer_choices import load_pc_profile, pc_profile_extras
from localization import tr
from paths import OFFLINE_DIR
from prebuilt_icons import THEMES as ICON_THEMES
from weather_panel_settings import PLUGIN as WEATHER_PANEL

_SECTION_RE = re.compile(r"^\[(.+)\]$")
_APPLETS_DESKTOP_CONTAINMENT = re.compile(r"^Containments\]\[(\d+)\]$")


@dataclass(frozen=True)
class AuditItem:
    """Single audited check mapping an installed artifact or setting to a feature."""

    feature: str
    label: str
    status: str  # "ok" | "missing" | "drifted"
    detail: str = ""
    weight: int = 1


@dataclass
class RepairReport:
    """Aggregated audit result showing match percentages and repair plan."""

    items: list[AuditItem] = field(default_factory=list)
    total_weight: int = 0
    ok_weight: int = 0
    match_percent: int = 100
    change_percent: int = 0
    missing_features: list[str] = field(default_factory=list)
    drifted_features: list[str] = field(default_factory=list)
    features_to_repair: list[str] = field(default_factory=list)

    def summary_lines(self) -> list[str]:
        """Return concise human-readable lines summarizing what needs repair and how much."""
        ok_count = sum(1 for item in self.items if item.status == "ok")
        missing_count = sum(1 for item in self.items if item.status == "missing")
        drifted_count = sum(1 for item in self.items if item.status == "drifted")
        lines = [
            tr(
                "Main profile match: {match}% ({ok}/{total} checks ok) — "
                "{change}% needs change ({missing} missing, {drifted} drifted)",
                match=self.match_percent,
                ok=ok_count,
                total=len(self.items),
                change=self.change_percent,
                missing=missing_count,
                drifted=drifted_count,
            )
        ]
        for item in self.items:
            if item.status != "ok":
                tag = item.status.upper()
                detail = f": {item.detail}" if item.detail else ""
                lines.append(f"  [{tag}] {item.label} ({item.feature}){detail}")
        if self.features_to_repair:
            lines.append(
                tr("Dynamic repair targets: {features}", features=", ".join(self.features_to_repair))
            )
        else:
            lines.append(tr("Everything already matches the main Tahoe profile."))
        return lines

    def to_dict(self) -> dict[str, object]:
        return {
            "match_percent": self.match_percent,
            "change_percent": self.change_percent,
            "total_weight": self.total_weight,
            "ok_weight": self.ok_weight,
            "missing_features": list(self.missing_features),
            "drifted_features": list(self.drifted_features),
            "features_to_repair": list(self.features_to_repair),
            "items": [
                {
                    "feature": item.feature,
                    "label": item.label,
                    "status": item.status,
                    "detail": item.detail,
                    "weight": item.weight,
                }
                for item in self.items
            ],
        }


def _parse_kde_ini(path: Path) -> dict[str, dict[str, str]]:
    """Parse a KDE INI file (including nested `[A][B]` groups) without mutating it."""
    sections: dict[str, dict[str, str]] = {}
    if not path.is_file():
        return sections
    current = ""
    try:
        raw_lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return sections
    for raw_line in raw_lines:
        line = raw_line.strip()
        if not line or line.startswith("#") or line.startswith(";"):
            continue
        match = _SECTION_RE.match(line)
        if match:
            current = match.group(1)
            sections.setdefault(current, {})
            continue
        if "=" in line:
            key, value = line.split("=", 1)
            sections.setdefault(current, {})[key.strip()] = value.strip()
    return sections


def _check_all_files(paths: list[Path]) -> list[Path]:
    return [path for path in paths if not path.exists()]


def _resolve_qt_dirs(
    qt_plugins: Path | None,
    qt_qml: Path | None,
) -> tuple[Path | None, Path | None]:
    if qt_plugins is None:
        try:
            qt_plugins = qt6_plugins_dir()
        except (OSError, Qt6PathsMissing):
            qt_plugins = None
    if qt_qml is None:
        try:
            qt_qml = qt6_qml_dir()
        except (OSError, Qt6PathsMissing):
            qt_qml = None
    return qt_plugins, qt_qml


def _expected_widget_ids(choices: dict, extras: dict) -> set[str]:
    """Collect every desktop + Notification Center widget package ID expected by pc-profile."""
    expected: set[str] = {WEATHER_PANEL}
    for name in choices.get("desktop_widget_selection") or ():
        expected.add(plugin_id_for(name))
    cc = extras.get("control_center")
    if isinstance(cc, dict):
        for entry in cc.get("notificationWidgets") or ():
            if isinstance(entry, dict) and entry.get("id"):
                expected.add(plugin_id_for(str(entry["id"])))
    return expected


def _audit_plasmoids(
    data_home: Path,
    qt_plugins: Path | None,
    qt_qml: Path | None,
    choices: dict,
    extras: dict,
) -> list[AuditItem]:
    items: list[AuditItem] = []
    if qt_plugins is not None and qt_qml is not None:
        native_missing = _check_all_files([
            qt_plugins / "plasma/applets/org.kde.mac.tahoe.liquid.taskmanager.so",
            qt_qml / "plasma/applet/org/kde/mac/tahoe/liquid/taskmanager/qmldir",
        ])
        stale_shadow = (data_home / "mac-tahoe-liquid-kde/qt6-plugins/plasma/applets/org.kde.mac.tahoe.liquid.taskmanager.so").exists()
        native_status = "missing" if native_missing else ("drifted" if stale_shadow else "ok")
        native_detail_parts = [p.name for p in native_missing]
        if stale_shadow:
            native_detail_parts.append("stale user qt6-plugins taskmanager.so shadow")
        items.append(AuditItem(
            "plasmoids",
            "Compiled Task Manager & Dock QML",
            native_status,
            ", ".join(native_detail_parts),
            weight=3,
        ))

    shell_root = data_home / "plasma/shells/org.kde.plasma.desktop"
    panel_qml = shell_root / "contents/views/Panel.qml"
    compact_qml = shell_root / "contents/applet/CompactApplet.qml"
    dc_menu = data_home / "plasma/plasmoids/org.kde.desktopcontainment/contents/ui/DesktopFolderMenu.qml"
    shell_issues: list[str] = []
    if not (shell_root / "metadata.json").is_file():
        shell_issues.append("shell metadata.json missing")
    if not compact_qml.is_file():
        shell_issues.append("CompactApplet.qml missing")
    if not panel_qml.is_file():
        shell_issues.append("Panel.qml missing")
    else:
        panel_text = panel_qml.read_text(encoding="utf-8", errors="ignore")
        if ("isTahoeBottomDock" not in panel_text
                or "id: dockPointer" not in panel_text
                or "useCustomPanelMask" not in panel_text):
            shell_issues.append("Panel.qml outdated (missing dockPointer/useCustomPanelMask)")
    if not dc_menu.is_file():
        shell_issues.append("DesktopFolderMenu.qml missing")
    items.append(AuditItem(
        "plasmoids",
        "Plasma shell & desktop context menu overrides",
        "missing" if any("missing" in issue and "outdated" not in issue for issue in shell_issues)
        else ("drifted" if shell_issues else "ok"),
        "; ".join(shell_issues),
        weight=2,
    ))

    plasmoid_root = data_home / "plasma/plasmoids"
    core_ids = [
        "org.kde.mac.tahoe.liquid.taskmanager",
        "org.kde.mac.tahoe.liquid.icontasks",
        "org.kde.mac-tahoe-liquid-kde.acrylicglass",
        "org.kde.mac-tahoe-liquid-kde.controlcenter",
        "org.kde.mac-tahoe-liquid-kde.notifications",
        "org.kde.mac-tahoe-liquid-kde.wifi",
        "org.kde.mac-tahoe-liquid-kde.bluetooth",
        "org.kde.mac-tahoe-liquid-kde.battery",
        "org.kde.mac-tahoe-liquid-kde.dockseparator",
        "org.kde.mac-tahoe-liquid-kde.downloads",
        "org.kde.mac-tahoe-liquid-kde.trashcan",
    ]
    if choices.get("launcher", "tahoe") == "tahoe":
        core_ids.append("org.kde.mac-tahoe-liquid-kde.launcher")
    missing_core = [pid for pid in core_ids if not (plasmoid_root / pid / "metadata.json").is_file()]
    tm_main = plasmoid_root / "org.kde.mac.tahoe.liquid.taskmanager/contents/ui/main.qml"
    if tm_main.is_file() and "useCustomPanelMask" not in tm_main.read_text(encoding="utf-8", errors="ignore"):
        missing_core.append("org.kde.mac.tahoe.liquid.taskmanager (outdated dock mask)")
    items.append(AuditItem(
        "plasmoids",
        "Core Tahoe plasmoid packages",
        "missing" if missing_core else "ok",
        f"missing {len(missing_core)}: {', '.join(missing_core[:4])}" if missing_core else "",
        weight=2,
    ))

    if choices.get("desktop_widgets", True):
        from desktop_widget_settings import NAMES as WIDGET_VARIANTS, PREFIX as WIDGET_PREFIX
        expected_ids = _expected_widget_ids(choices, extras) | {
            f"{WIDGET_PREFIX}{variant}" for variant in WIDGET_VARIANTS
        }
        missing_widgets: list[str] = []
        drifted_widgets: list[str] = []
        for pid in sorted(expected_ids):
            pkg_dir = plasmoid_root / pid
            if not (pkg_dir / "metadata.json").is_file():
                missing_widgets.append(pid)
                continue
            if pid.startswith("org.kde.mac-tahoe-liquid-kde.batteries"):
                base_widget = plasmoid_root / "org.kde.mac-tahoe-liquid-kde.batteries/contents/ui/BatteriesWidget.qml"
                if not base_widget.is_file():
                    drifted_widgets.append("org.kde.mac-tahoe-liquid-kde.batteries (missing BatteriesWidget.qml)")
            elif pid.startswith(WIDGET_PREFIX) and pid.removeprefix(WIDGET_PREFIX) in WIDGET_VARIANTS:
                if not (pkg_dir / "contents/ui/EmbeddedWidget.qml").is_file():
                    drifted_widgets.append(f"{pid} (missing EmbeddedWidget.qml)")
                    continue
                glass_name = "TextGlass.qml" if pid.endswith("clock-glass-text") else "LiquidGlass.qml"
                glass_qml = pkg_dir / "contents/ui/components" / glass_name
                if glass_qml.is_file() and "_embeddedWallpaperProxy" not in glass_qml.read_text(encoding="utf-8", errors="ignore"):
                    drifted_widgets.append(f"{pid} ({glass_name} missing embedded backdrop)")
        widget_status = "missing" if missing_widgets else ("drifted" if drifted_widgets else "ok")
        widget_issues = [*missing_widgets, *drifted_widgets]
        items.append(AuditItem(
            "plasmoids",
            "Desktop & Notification Center widgets",
            widget_status,
            ", ".join(widget_issues[:4]) + (f" (+{len(widget_issues) - 4} more)" if len(widget_issues) > 4 else ""),
            weight=2,
        ))
    return items


def _audit_kwin_and_styles(
    config_home: Path,
    data_home: Path,
    qt_plugins: Path | None,
    qt_qml: Path | None,
    kwinrc: dict[str, dict[str, str]],
) -> list[AuditItem]:
    items: list[AuditItem] = []
    if qt_plugins is not None and qt_qml is not None:
        gm_missing = _check_all_files([
            qt_plugins / "plasma/applets/org.kde.mac.tahoe.liquid.globalmenu.so",
            qt_qml / "plasma/applet/org/kde/mac/tahoe/liquid/globalmenu/qmldir",
            qt_qml / "org/kde/mac/tahoe/launcher/libmactahoelauncher.so",
        ])
        gm_shadow = (data_home / "mac-tahoe-liquid-kde/qt6-plugins/plasma/applets/org.kde.mac.tahoe.liquid.globalmenu.so").exists()
        gm_status = "missing" if gm_missing else ("drifted" if gm_shadow else "ok")
        gm_parts = [p.name for p in gm_missing]
        if gm_shadow:
            gm_parts.append("stale user qt6-plugins globalmenu.so shadow")
        items.append(AuditItem(
            "globalmenu",
            "Global Menu applet",
            gm_status,
            ", ".join(gm_parts),
            weight=2,
        ))

        glass_missing = _check_all_files([
            qt_plugins / "kwin/effects/plugins/liquidglass.so",
            qt_plugins / "kwin/effects/configs/kwin_liquidglass_config.so",
            data_home / "kwin/effects/mttkde_controlcenter_transition/metadata.json",
        ])
    else:
        glass_missing = _check_all_files([
            data_home / "kwin/effects/mttkde_controlcenter_transition/metadata.json",
        ])

    glass_drift: list[str] = []
    plugins_sec = kwinrc.get("Plugins", {})
    if plugins_sec.get("liquidglassEnabled", "").lower() != "true":
        glass_drift.append("liquidglassEnabled != true")
    glass_sec = kwinrc.get("Effect-liquidglass", {})
    if qt_plugins is not None and not glass_missing:
        glass_so = qt_plugins / "kwin/effects/plugins/liquidglass.so"
        effect_cpp = OFFLINE_DIR / "kwin-effects/acrylic-glass/src/effect.cpp"
        if glass_so.is_file() and effect_cpp.is_file() and glass_so.stat().st_mtime < effect_cpp.stat().st_mtime:
            glass_drift.append("liquidglass.so older than source")
    raw_materials = glass_sec.get("ComponentMaterials", "")
    if not raw_materials:
        glass_drift.append("ComponentMaterials missing")
    else:
        try:
            mats = json.loads(raw_materials)
            dock_mat = mats.get("dock", {})
            if dock_mat.get("EdgeLensDepth") != 55:
                glass_drift.append(f"dock EdgeLensDepth={dock_mat.get('EdgeLensDepth')} != 55")
            if dock_mat.get("SurfaceBlur") != 0:
                glass_drift.append(f"dock SurfaceBlur={dock_mat.get('SurfaceBlur')} != 0")
        except ValueError:
            glass_drift.append("ComponentMaterials invalid JSON")
    items.append(AuditItem(
        "acrylic_glass",
        "Acrylic Glass effect & Dock optics",
        "missing" if glass_missing else ("drifted" if glass_drift else "ok"),
        "; ".join([*(p.name for p in glass_missing), *glass_drift]),
        weight=2,
    ))

    if qt_plugins is not None:
        rc_missing = _check_all_files([
            qt_plugins / "kwin/effects/plugins/kwin4_effect_shapecorners.so",
        ])
        rc_enabled = plugins_sec.get("kwin4_effect_shapecornersEnabled", "").lower() == "true"
        items.append(AuditItem(
            "rounded_corners",
            "KDE Rounded Corners effect",
            "missing" if rc_missing else ("drifted" if not rc_enabled else "ok"),
            "plugin missing" if rc_missing else ("effect disabled in kwinrc" if not rc_enabled else ""),
            weight=2,
        ))

    kv_missing = _check_all_files([
        config_home / "Kvantum/mac-tahoe-liquid-kde/mac-tahoe-liquid-kde.kvconfig",
        config_home / "Kvantum/mac-tahoe-liquid-kdeDark/mac-tahoe-liquid-kdeDark.kvconfig",
        data_home / "mac-tahoe-liquid-kde/qml-overrides/org/kde/mac/tahoe/menubar/qmldir",
        *([qt_plugins / "styles/libmactahoestyle.so"] if qt_plugins is not None else []),
    ])
    kv_outdated = ""
    menubar_so = data_home / "mac-tahoe-liquid-kde/qml-overrides/org/kde/mac/tahoe/menubar/libmactahoemenubar.so"
    menubar_cpp = OFFLINE_DIR / "menubar-plugin/menubarcontroller.cpp"
    if menubar_so.is_file() and menubar_cpp.is_file() and menubar_so.stat().st_mtime < menubar_cpp.stat().st_mtime:
        kv_outdated = "menubar-plugin binary older than source"
    items.append(AuditItem(
        "kvantum",
        "Kvantum theme & continuous menu corners",
        "missing" if kv_missing else ("drifted" if kv_outdated else "ok"),
        kv_outdated or ", ".join(p.name for p in kv_missing),
        weight=1,
    ))
    return items


def _audit_theme_assets(
    home: Path,
    data_home: Path,
    config_home: Path,
    kwinrc: dict[str, dict[str, str]],
    choices: dict,
) -> list[AuditItem]:
    items: list[AuditItem] = []

    plasma_missing = _check_all_files([
        data_home / "plasma/desktoptheme/MacTahoeLiquidKde-Light/metadata.json",
        data_home / "plasma/desktoptheme/MacTahoeLiquidKde-Dark/metadata.json",
    ])
    items.append(AuditItem("plasma_theme", "Plasma Desktop Theme", "missing" if plasma_missing else "ok",
                           ", ".join(p.parent.name for p in plasma_missing)))

    dec_missing = _check_all_files([
        data_home / "aurorae/themes/MacTahoeLiquidKde-Light/metadata.json",
        data_home / "aurorae/themes/MacTahoeLiquidKde-Dark/metadata.json",
    ])
    dec_drift = ""
    btn_left = kwinrc.get("org.kde.kdecoration2", {}).get("ButtonsOnLeft", "")
    if choices.get("button_position") == "left" and not btn_left.startswith("X"):
        dec_drift = f"ButtonsOnLeft={btn_left or 'unset'} (expected left macOS buttons)"
    items.append(AuditItem(
        "window_decorations",
        "Aurorae window decorations & button layout",
        "missing" if dec_missing else ("drifted" if dec_drift else "ok"),
        dec_drift or ", ".join(p.parent.name for p in dec_missing),
    ))

    cs_files = list((data_home / "color-schemes").glob("MacTahoe*.colors")) if (data_home / "color-schemes").is_dir() else []
    items.append(AuditItem("color_schemes", "Color Schemes", "ok" if len(cs_files) >= 2 else "missing",
                           "missing MacTahoe*.colors" if len(cs_files) < 2 else ""))

    icon_missing = [name for name in ICON_THEMES if not (data_home / "icons" / name / "index.theme").is_file()]
    items.append(AuditItem("icons", "MacTahoe Icon Themes", "missing" if icon_missing else "ok",
                           ", ".join(icon_missing)))

    cursor_missing = _check_all_files([
        data_home / "icons/MacTahoeLiquidKde/index.theme",
        data_home / "icons/MacTahoeLiquidKde-Dark/index.theme",
    ])
    items.append(AuditItem("cursors", "MacTahoe Cursors", "missing" if cursor_missing else "ok",
                           ", ".join(p.parent.name for p in cursor_missing)))

    laf_missing = _check_all_files([
        data_home / "plasma/look-and-feel/org.kde.mac-tahoe-liquid-kde.light/metadata.json",
        data_home / "plasma/look-and-feel/org.kde.mac-tahoe-liquid-kde.dark/metadata.json",
    ])
    items.append(AuditItem("global_theme", "Plasma Look-and-Feel packages",
                           "missing" if laf_missing else "ok",
                           ", ".join(p.parent.name for p in laf_missing)))

    fonts_dir = data_home / "fonts"
    has_sf_fonts = fonts_dir.is_dir() and any(fonts_dir.glob("SF*"))
    fontconfig_ok = (config_home / "fontconfig/conf.d/60-mac-tahoe-sf-pro-bold.conf").is_file()
    items.append(AuditItem(
        "fonts",
        "SF Pro & SF Mono fonts",
        "ok" if (has_sf_fonts and fontconfig_ok) else "missing",
        "missing SF fonts or fontconfig rule" if not (has_sf_fonts and fontconfig_ok) else "",
    ))

    wp_root = data_home / "wallpapers"
    required_wps = ("MacSunset", "MacGoldenGate", "MacGoldenGate-Day", "MacGoldenGate-Evening", "MacGoldenGate-Night", "MacTahoe")
    missing_wps = [w for w in required_wps if not (wp_root / w).is_dir()]
    items.append(AuditItem(
        "wallpapers",
        "Bundled Tahoe & Golden Gate wallpapers",
        "missing" if missing_wps else "ok",
        ", ".join(missing_wps),
        weight=2,
    ))

    gtk_missing = _check_all_files([
        home / ".themes/MacTahoeLiquidKde-Light/gtk-3.0/gtk.css",
        home / ".themes/MacTahoeLiquidKde-Dark/gtk-3.0/gtk.css",
        config_home / "gtk-4.0/gtk.css",
    ])
    items.append(AuditItem("gtk", "GTK 2/3/4 themes", "missing" if gtk_missing else "ok",
                           ", ".join(str(p.name) for p in gtk_missing)))

    sounds_ok = (data_home / "sounds/MacTahoeLiquidKde/index.theme").is_file()
    items.append(AuditItem("sounds", "Tahoe Sound Theme", "ok" if sounds_ok else "missing",
                           "MacTahoeLiquidKde sound theme missing" if not sounds_ok else ""))

    kitty_ok = (data_home / "mac-tahoe-liquid-kde/terminal/kitty/kitty.conf").is_file()
    items.append(AuditItem("terminal", "Tahoe Terminal (Kitty)", "ok" if kitty_ok else "missing",
                           "terminal/kitty/kitty.conf missing" if not kitty_ok else ""))
    return items


def _audit_layout_and_pc_profile(
    config_home: Path,
    choices: dict,
    extras: dict,
) -> list[AuditItem]:
    """Compare live Plasma panels, Dock sizing/magnification, and Control Center against pc-profile."""
    applets_path = config_home / "plasma-org.kde.plasma.desktop-appletsrc"
    if not applets_path.is_file():
        return [AuditItem("layout", "Top bar & Dock layout", "missing",
                          "plasma-org.kde.plasma.desktop-appletsrc missing", weight=3)]

    sections = _parse_kde_ini(applets_path)
    plugins_present = {
        sec.get("plugin", "")
        for name, sec in sections.items()
        if "plugin" in sec and name.startswith("Containments]")
    }
    missing_bars: list[str] = []
    if choices.get("panel", True) and "org.kde.mac.tahoe.liquid.globalmenu" not in plugins_present:
        missing_bars.append("Global Menu top bar")
    if choices.get("dock", True) and "org.kde.mac.tahoe.liquid.icontasks" not in plugins_present:
        missing_bars.append("Tahoe Dock (icontasks)")
    if missing_bars:
        return [AuditItem("layout", "Top bar & Dock layout", "missing",
                          f"missing: {', '.join(missing_bars)}", weight=3)]

    drift: list[str] = []
    # Find Dock applet General config and verify size/magnification match pc-profile.
    for name, sec in sections.items():
        if sec.get("plugin") == "org.kde.mac.tahoe.liquid.icontasks":
            gen = sections.get(f"{name}][Configuration][General", {})
            exp_size = str(extras.get("dock_size", 85))
            exp_mag = str(extras.get("dock_magnification", 140))
            if gen.get("dockSize") != exp_size:
                drift.append(f"dockSize={gen.get('dockSize', 'unset')} != {exp_size}")
            if gen.get("dockMagnification") != exp_mag:
                drift.append(f"dockMagnification={gen.get('dockMagnification', 'unset')} != {exp_mag}")
            if extras.get("dock_mac_os_icons") and gen.get("macOSDockIcons", "").lower() != "true":
                drift.append("macOSDockIcons != true")
        elif sec.get("plugin") == "org.kde.mac-tahoe-liquid-kde.launcher":
            lc = extras.get("launcher_config") or {}
            gen = sections.get(f"{name}][Configuration][General", {})
            if lc and str(gen.get("launcherPreset", "")) != str(lc.get("launcherPreset", 1)):
                drift.append(f"launcherPreset={gen.get('launcherPreset', 'unset')} != {lc.get('launcherPreset', 1)}")

    # Detect leftover stock widgets in the top panel if half-installed from an older installer.
    removed_top = set(extras.get("top_bar_remove_widgets") or ())
    if removed_top:
        globalmenu_containment = next(
            (name.split("][Applets][", 1)[0] for name, sec in sections.items()
             if sec.get("plugin") == "org.kde.mac.tahoe.liquid.globalmenu" and "][Applets][" in name),
            None,
        )
        if globalmenu_containment:
            stray = [
                sec.get("plugin", "")
                for name, sec in sections.items()
                if name.startswith(globalmenu_containment + "][Applets][")
                and name.count("][") == 3
                and sec.get("plugin") in removed_top
            ]
            if stray:
                drift.append(f"stray top-bar widgets: {', '.join(sorted(set(stray)))}")

    return [AuditItem(
        "layout",
        "Top bar, Dock & pc-profile alignment",
        "drifted" if drift else "ok",
        "; ".join(drift),
        weight=3,
    )]


def _audit_login_apps_and_extras(
    home: Path,
    data_home: Path,
    config_home: Path,
    *,
    check_system_paths: bool = True,
) -> list[AuditItem]:
    items: list[AuditItem] = []

    lock_dir = data_home / "plasma/shells/org.kde.plasma.desktop/contents/lockscreen"
    sddm_missing = _check_all_files([
        lock_dir / "TahoeClock.qml",
        lock_dir / "LockScreenUi.qml",
        home / ".local/bin/sddm-wallpaper-sync",
        home / ".local/bin/sddm-clock-sync",
    ])
    if check_system_paths and Path("/usr/share/sddm/themes").is_dir():
        if not Path("/usr/share/sddm/themes/Apple.Tahoe/metadata.desktop").is_file():
            sddm_missing.append(Path("/usr/share/sddm/themes/Apple.Tahoe/metadata.desktop"))
    lock_ini = _parse_kde_ini(config_home / "kscreenlockerrc")
    wp_image = lock_ini.get("Greeter][Wallpaper][org.kde.image][General", {}).get("Image", "")
    sddm_drift: list[str] = []
    if not wp_image:
        sddm_drift.append("kscreenlockerrc wallpaper unset")
    if check_system_paths and Path("/etc/sddm.conf.d").is_dir():
        conf = Path("/etc/sddm.conf.d/kde_settings.conf")
        if not conf.is_file() or "Current=Apple.Tahoe" not in conf.read_text(encoding="utf-8", errors="ignore"):
            sddm_drift.append("SDDM Current != Apple.Tahoe")
    items.append(AuditItem(
        "sddm",
        "Lock Screen & SDDM Login Screen sync",
        "missing" if sddm_missing else ("drifted" if sddm_drift else "ok"),
        "; ".join([*(p.name for p in sddm_missing), *sddm_drift]),
        weight=2,
    ))

    bin_dir = home / ".local/bin"
    helper_missing = _check_all_files([
        bin_dir / "airplay-vnc",
        bin_dir / "mactahoe-airdrop",
        bin_dir / "ram-cleaner",
        bin_dir / "mac-tahoe-menubar",
        bin_dir / "mac-tahoe-folder-customize",
        bin_dir / "mac-tahoe-quicklook",
        bin_dir / "liquid-service-manager",
        data_home / "mac-tahoe-liquid-kde/apps/quicklook/qml/Main.qml",
        data_home / "dbus-1/services/org.gnome.NautilusPreviewer.service",
        config_home / "mac-tahoe-menubar.json",
        config_home / "uxplay-tray/config.json",
    ])
    dep_missing: list[str] = []
    if check_system_paths and is_debian_family():
        for pkg in (
            "uxplay",
            "krfb",
            "adwaita-icon-theme",
            "breeze-icon-theme",
            "python3-pyqt6.qtqml",
            "qml6-module-qtmultimedia",
            "ffmpeg",
            "gjs",
            "gnome-sushi",
            "python3-nautilus",
        ):
            if not package_installed(pkg):
                dep_missing.append(pkg)
        if not (shutil.which("localsend_app") or shutil.which("localsend") or Path("/opt/localsend_app/localsend_app").is_file()):
            dep_missing.append("localsend")
    items.append(AuditItem(
        "apps",
        "Tahoe helpers, AirPlay/AirDrop & packages",
        "missing" if (helper_missing or dep_missing) else "ok",
        ", ".join([*(p.name for p in helper_missing), *dep_missing]),
        weight=2,
    ))

    ext_dir = data_home / "nautilus-python/extensions"
    naut_missing = _check_all_files([
        ext_dir / "mactahoe_finder_menu.py",
        ext_dir / "mactahoe_customize_folder.py",
        ext_dir / "mactahoe_share.py",
        ext_dir / "mactahoe_quicklook.py",
        home / ".config/nautilus/gtk.css",
    ])
    items.append(AuditItem("nautilus", "Finder (Nautilus) extensions & CSS",
                           "missing" if naut_missing else "ok",
                           ", ".join(p.name for p in naut_missing)))

    clip_missing = _check_all_files([
        bin_dir / "mac-tahoe-clipd",
        bin_dir / "mac-tahoe-clipboard",
        config_home / "autostart/mac-tahoe-clipd.desktop",
    ])
    items.append(AuditItem("clipboard", "Tahoe Clipboard manager",
                           "missing" if clip_missing else "ok",
                           ", ".join(p.name for p in clip_missing)))

    portals_ok = (config_home / "xdg-desktop-portal/kde-portals.conf").is_file()
    items.append(AuditItem("portals", "KDE desktop portals",
                           "ok" if portals_ok else "missing",
                           "kde-portals.conf missing" if not portals_ok else ""))
    return items


def audit_installation(
    *,
    home: Path | None = None,
    data_home: Path | None = None,
    config_home: Path | None = None,
    qt_plugins: Path | None = None,
    qt_qml: Path | None = None,
    choices: dict | None = None,
    extras: dict | None = None,
    check_system_paths: bool | None = None,
) -> RepairReport:
    """Inspect the active system/profile against `pc-profile.json` and repo assets."""
    real_home = Path.home()
    resolved_home = real_home if home is None else Path(home)
    resolved_data = Path(os.environ.get("XDG_DATA_HOME") or resolved_home / ".local/share") if data_home is None else Path(data_home)
    resolved_cfg = Path(os.environ.get("XDG_CONFIG_HOME") or resolved_home / ".config") if config_home is None else Path(config_home)
    if check_system_paths is None:
        check_system_paths = resolved_home == real_home and qt_plugins is None

    resolved_qt_plugins, resolved_qt_qml = _resolve_qt_dirs(qt_plugins, qt_qml)
    profile_choices = load_pc_profile() if choices is None else choices
    profile_extras = pc_profile_extras() if extras is None else extras
    kwinrc = _parse_kde_ini(resolved_cfg / "kwinrc")

    items: list[AuditItem] = []
    items.extend(_audit_plasmoids(resolved_data, resolved_qt_plugins, resolved_qt_qml, profile_choices, profile_extras))
    items.extend(_audit_kwin_and_styles(resolved_cfg, resolved_data, resolved_qt_plugins, resolved_qt_qml, kwinrc))
    items.extend(_audit_theme_assets(resolved_home, resolved_data, resolved_cfg, kwinrc, profile_choices))
    items.extend(_audit_layout_and_pc_profile(resolved_cfg, profile_choices, profile_extras))
    items.extend(_audit_login_apps_and_extras(resolved_home, resolved_data, resolved_cfg, check_system_paths=check_system_paths))

    total_weight = sum(item.weight for item in items)
    ok_weight = sum(item.weight for item in items if item.status == "ok")
    match_percent = round(100 * ok_weight / total_weight) if total_weight else 100
    change_percent = 100 - match_percent

    missing_features: list[str] = []
    drifted_features: list[str] = []
    to_repair: list[str] = []
    for item in items:
        if item.status == "missing" and item.feature not in missing_features:
            missing_features.append(item.feature)
        if item.status != "ok" and item.feature not in to_repair:
            to_repair.append(item.feature)
    for item in items:
        if item.status == "drifted" and item.feature not in missing_features and item.feature not in drifted_features:
            drifted_features.append(item.feature)

    return RepairReport(
        items=items,
        total_weight=total_weight,
        ok_weight=ok_weight,
        match_percent=match_percent,
        change_percent=change_percent,
        missing_features=missing_features,
        drifted_features=drifted_features,
        features_to_repair=to_repair,
    )


def build_repair_features(
    report: RepairReport,
    base_features: dict[str, object],
    *,
    all_features: list[str],
    force_all: bool = False,
) -> dict[str, object]:
    """Build an installer feature map enabling only components needing repair (unless force_all)."""
    feat = dict(base_features)
    needed = set(report.features_to_repair)
    if force_all:
        for key in all_features:
            if key not in ("oled_care",):
                feat[key] = True
    else:
        for key in all_features:
            if key in ("apply_theme", "kconf_update", "oled_care"):
                continue
            feat[key] = key in needed
        # Keep paired dependencies consistent when repairing a subset.
        if feat.get("plasmoids"):
            feat["clipboard"] = True
        if feat.get("nautilus"):
            feat["nautilus_bookmarks"] = True
        if feat.get("layout") or feat.get("wallpapers"):
            feat["sddm"] = feat.get("sddm") or ("sddm" in needed)
    feat["apply_theme"] = True
    feat["kconf_update"] = True
    feat["_reset_wallpapers"] = bool(feat.get("wallpapers"))
    feat["_preserve_layout"] = not bool(feat.get("layout"))
    return feat


__all__ = [
    "AuditItem",
    "RepairReport",
    "audit_installation",
    "build_repair_features",
]
