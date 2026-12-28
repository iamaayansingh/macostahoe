# COPYRIGHT AND PROVENANCE NOTICE
# Project: https://github.com/iamaayansingh/macostahoe
# SPDX-License-Identifier: GPL-3.0-or-later

"""Verify dynamic installation audit, diff percentages, and targeted repair."""

import json
from pathlib import Path
import subprocess
import sys

import dynamic_repair as dr
from prebuilt_icons import THEMES as ICON_THEMES


def _populate_complete_install(root: Path, choices: dict, extras: dict) -> tuple[Path, Path, Path, Path, Path]:
    home = root / "home"
    data = home / ".local/share"
    cfg = home / ".config"
    qt_plugins = root / "qt_plugins"
    qt_qml = root / "qt_qml"

    for p in (
        qt_plugins / "plasma/applets/org.kde.mac.tahoe.liquid.taskmanager.so",
        qt_qml / "plasma/applet/org/kde/mac/tahoe/liquid/taskmanager/qmldir",
        qt_plugins / "plasma/applets/org.kde.mac.tahoe.liquid.globalmenu.so",
        qt_qml / "plasma/applet/org/kde/mac/tahoe/liquid/globalmenu/qmldir",
        qt_qml / "org/kde/mac/tahoe/launcher/libmactahoelauncher.so",
        qt_plugins / "kwin/effects/plugins/liquidglass.so",
        qt_plugins / "kwin/effects/configs/kwin_liquidglass_config.so",
        data / "kwin/effects/mttkde_controlcenter_transition/metadata.json",
        data / "plasma/plasmoids/org.kde.mac-tahoe-liquid-kde.batteries/contents/ui/BatteriesWidget.qml",
        qt_plugins / "kwin/effects/plugins/kwin4_effect_shapecorners.so",
        cfg / "Kvantum/mac-tahoe-liquid-kde/mac-tahoe-liquid-kde.kvconfig",
        cfg / "Kvantum/mac-tahoe-liquid-kdeDark/mac-tahoe-liquid-kdeDark.kvconfig",
        data / "mac-tahoe-liquid-kde/qml-overrides/org/kde/mac/tahoe/menubar/qmldir",
        qt_plugins / "styles/libmactahoestyle.so",
        data / "plasma/shells/org.kde.plasma.desktop/metadata.json",
        data / "plasma/shells/org.kde.plasma.desktop/contents/applet/CompactApplet.qml",
        data / "plasma/plasmoids/org.kde.desktopcontainment/contents/ui/DesktopFolderMenu.qml",
        data / "plasma/desktoptheme/MacTahoeLiquidKde-Light/metadata.json",
        data / "plasma/desktoptheme/MacTahoeLiquidKde-Dark/metadata.json",
        data / "aurorae/themes/MacTahoeLiquidKde-Light/metadata.json",
        data / "aurorae/themes/MacTahoeLiquidKde-Dark/metadata.json",
        data / "color-schemes/MacTahoeLight.colors",
        data / "color-schemes/MacTahoeDark.colors",
        data / "icons/MacTahoeLiquidKde/index.theme",
        data / "icons/MacTahoeLiquidKde-Dark/index.theme",
        data / "plasma/look-and-feel/org.kde.mac-tahoe-liquid-kde.light/metadata.json",
        data / "plasma/look-and-feel/org.kde.mac-tahoe-liquid-kde.dark/metadata.json",
        data / "fonts/SF-Pro-Display-Regular.otf",
        cfg / "fontconfig/conf.d/60-mac-tahoe-sf-pro-bold.conf",
        home / ".themes/MacTahoeLiquidKde-Light/gtk-3.0/gtk.css",
        home / ".themes/MacTahoeLiquidKde-Dark/gtk-3.0/gtk.css",
        cfg / "gtk-4.0/gtk.css",
        data / "sounds/MacTahoeLiquidKde/index.theme",
        data / "mac-tahoe-liquid-kde/terminal/kitty/kitty.conf",
        data / "plasma/shells/org.kde.plasma.desktop/contents/lockscreen/TahoeClock.qml",
        data / "plasma/shells/org.kde.plasma.desktop/contents/lockscreen/LockScreenUi.qml",
        home / ".local/bin/sddm-wallpaper-sync",
        home / ".local/bin/sddm-clock-sync",
        home / ".local/bin/airplay-vnc",
        home / ".local/bin/mactahoe-airdrop",
        home / ".local/bin/ram-cleaner",
        home / ".local/bin/mac-tahoe-menubar",
        home / ".local/bin/mac-tahoe-folder-customize",
        home / ".local/bin/mac-tahoe-quicklook",
        home / ".local/bin/liquid-service-manager",
        data / "mac-tahoe-liquid-kde/apps/quicklook/qml/Main.qml",
        data / "dbus-1/services/org.gnome.NautilusPreviewer.service",
        cfg / "mac-tahoe-menubar.json",
        cfg / "uxplay-tray/config.json",
        data / "nautilus-python/extensions/mactahoe_finder_menu.py",
        data / "nautilus-python/extensions/mactahoe_customize_folder.py",
        data / "nautilus-python/extensions/mactahoe_share.py",
        data / "nautilus-python/extensions/mactahoe_quicklook.py",
        cfg / "nautilus/gtk.css",
        home / ".local/bin/mac-tahoe-clipd",
        home / ".local/bin/mac-tahoe-clipboard",
        cfg / "autostart/mac-tahoe-clipd.desktop",
        cfg / "xdg-desktop-portal/kde-portals.conf",
    ):
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text("ok", encoding="utf-8")

    panel_qml = data / "plasma/shells/org.kde.plasma.desktop/contents/views/Panel.qml"
    panel_qml.parent.mkdir(parents=True, exist_ok=True)
    panel_qml.write_text(
        "Item { property bool isTahoeBottomDock: true; property bool useCustomPanelMask: true; HoverHandler { id: dockPointer } }\n",
        encoding="utf-8",
    )

    for name in ICON_THEMES:
        idx = data / "icons" / name / "index.theme"
        idx.parent.mkdir(parents=True, exist_ok=True)
        idx.write_text("[Icon Theme]\n", encoding="utf-8")

    for wp in ("MacSunset", "MacGoldenGate", "MacGoldenGate-Day", "MacGoldenGate-Evening", "MacGoldenGate-Night", "MacTahoe"):
        (data / "wallpapers" / wp).mkdir(parents=True, exist_ok=True)

    from desktop_widget_settings import NAMES as WIDGET_VARIANTS, PREFIX as WIDGET_PREFIX
    for pid in (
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
        "org.kde.mac-tahoe-liquid-kde.launcher",
        "com.jaxparrow07.macoswidgets.weatherpanel",
        "org.kde.mac-tahoe-liquid-kde.batteries-medium",
        *(f"{WIDGET_PREFIX}{variant}" for variant in WIDGET_VARIANTS),
    ):
        pkg = data / "plasma/plasmoids" / pid
        meta = pkg / "metadata.json"
        meta.parent.mkdir(parents=True, exist_ok=True)
        meta.write_text("{}", encoding="utf-8")
        if pid.startswith(WIDGET_PREFIX):
            embedded = pkg / "contents/ui/EmbeddedWidget.qml"
            embedded.parent.mkdir(parents=True, exist_ok=True)
            embedded.write_text("import QtQuick\nItem {}\n", encoding="utf-8")

    mats = json.dumps({"dock": {"EdgeLensDepth": 55, "SurfaceBlur": 0}})
    (cfg / "kwinrc").write_text(
        "[Plugins]\nliquidglassEnabled=true\nkwin4_effect_shapecornersEnabled=true\n\n"
        f"[Effect-liquidglass]\nComponentMaterials={mats}\n\n"
        "[org.kde.kdecoration2]\nButtonsOnLeft=XIA\n",
        encoding="utf-8",
    )
    (cfg / "kscreenlockerrc").write_text(
        "[Greeter][Wallpaper][org.kde.image][General]\nImage=/tmp/sunset.jpg\n",
        encoding="utf-8",
    )
    (cfg / "plasma-org.kde.plasma.desktop-appletsrc").write_text(
        "[Containments][1][Applets][2]\nplugin=org.kde.mac.tahoe.liquid.globalmenu\n\n"
        "[Containments][3][Applets][4]\nplugin=org.kde.mac.tahoe.liquid.icontasks\n\n"
        "[Containments][3][Applets][4][Configuration][General]\n"
        f"dockSize={extras.get('dock_size', 85)}\n"
        f"dockMagnification={extras.get('dock_magnification', 140)}\n"
        "macOSDockIcons=true\n\n"
        "[Containments][3][Applets][5]\nplugin=org.kde.mac-tahoe-liquid-kde.launcher\n\n"
        "[Containments][3][Applets][5][Configuration][General]\n"
        "launcherPreset=1\n",
        encoding="utf-8",
    )
    return home, data, cfg, qt_plugins, qt_qml


def test_complete_profile_audits_100_percent(tmp_path):
    from installer_choices import load_pc_profile, pc_profile_extras
    choices = load_pc_profile()
    extras = pc_profile_extras()
    home, data, cfg, qt_p, qt_q = _populate_complete_install(tmp_path, choices, extras)
    report = dr.audit_installation(
        home=home, data_home=data, config_home=cfg, qt_plugins=qt_p, qt_qml=qt_q,
        choices=choices, extras=extras, check_system_paths=False,
    )
    assert report.match_percent == 100
    assert report.change_percent == 0
    assert report.features_to_repair == []


def test_half_installed_profile_detects_missing_and_drifted_and_builds_targeted_plan(tmp_path):
    from installer_choices import load_pc_profile, pc_profile_extras
    import cli
    choices = load_pc_profile()
    extras = pc_profile_extras()
    home, data, cfg, qt_p, qt_q = _populate_complete_install(tmp_path, choices, extras)

    # Simulate partial / older installer leftovers:
    # 1) Missing notification center widget clock-square
    (data / "plasma/plasmoids/com.jaxparrow07.macoswidgets.clock-square/metadata.json").unlink()
    # 2) Partial shell override without metadata.json
    (data / "plasma/shells/org.kde.plasma.desktop/metadata.json").unlink()
    # 3) Old dock shader config without EdgeLensDepth on dock
    mats = json.dumps({"dock": {"SurfaceBlur": 1}})
    (cfg / "kwinrc").write_text(
        "[Plugins]\nliquidglassEnabled=true\nkwin4_effect_shapecornersEnabled=true\n\n"
        f"[Effect-liquidglass]\nComponentMaterials={mats}\n\n"
        "[org.kde.kdecoration2]\nButtonsOnLeft=XIA\n",
        encoding="utf-8",
    )
    # 4) Old dock size & magnification
    appletsrc = cfg / "plasma-org.kde.plasma.desktop-appletsrc"
    appletsrc.write_text(appletsrc.read_text().replace("dockSize=85", "dockSize=64"))

    report = dr.audit_installation(
        home=home, data_home=data, config_home=cfg, qt_plugins=qt_p, qt_qml=qt_q,
        choices=choices, extras=extras, check_system_paths=False,
    )
    assert 0 < report.match_percent < 100
    assert report.match_percent + report.change_percent == 100
    assert set(report.features_to_repair) == {"plasmoids", "acrylic_glass", "layout"}

    baseline = dict(cli.DEFAULT_FEATURES)
    plan = dr.build_repair_features(report, baseline, all_features=cli.ALL_FEATURES)
    assert plan["plasmoids"] is True
    assert plan["acrylic_glass"] is True
    assert plan["layout"] is True
    assert plan["clipboard"] is True
    # Already-intact components are skipped during dynamic repair
    assert plan["fonts"] is False
    assert plan["icons"] is False
    assert plan["rounded_corners"] is False
    assert plan["_preserve_layout"] is False


def test_cli_audit_json_and_dynamic_repair_selection(sandbox, monkeypatch, repo):
    result = subprocess.run(
        [str(repo / "install"), "--audit", "--json"],
        cwd=repo, capture_output=True, text=True, timeout=15,
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert 0 <= payload["match_percent"] <= 100
    assert payload["match_percent"] + payload["change_percent"] == 100

    import cli
    import desktop_diagnostics
    import os
    captured = {}

    saved_env = dict(os.environ)
    try:
        os.environ.pop("MTTKDE_WIZARD_OPTIONS", None)
        os.environ["MTTKDE_PC_PROFILE"] = "0"
        os.environ["MTTKDE_EXISTING_INSTALL"] = "false"
        monkeypatch.setattr(cli, "_require_root_and_drop_to_user", lambda *_: True)
        monkeypatch.setattr(cli, "confirm", lambda *_: True)
        monkeypatch.setattr(cli, "check_for_updates", lambda **_: False)
        monkeypatch.setattr(cli, "desktop_load_errors", lambda _: [])
        monkeypatch.setattr(cli, "_run_install_body", lambda feat: captured.update(feat) or 0)
        monkeypatch.setattr(desktop_diagnostics, "panel_inventory", lambda *_: {"panels": []})

        fake_report = dr.RepairReport(
            items=[
                dr.AuditItem("globalmenu", "Global Menu", "missing", "so missing", weight=2),
                dr.AuditItem("fonts", "Fonts", "ok", weight=1),
            ],
            total_weight=3,
            ok_weight=1,
            match_percent=33,
            change_percent=67,
            missing_features=["globalmenu"],
            drifted_features=[],
            features_to_repair=["globalmenu"],
        )
        monkeypatch.setattr(dr, "audit_installation", lambda **_kw: fake_report)

        assert cli.run_install(["--repair"]) == 0
        assert captured["globalmenu"] is True
        assert captured["fonts"] is False
        assert captured["apply_theme"] is True
    finally:
        os.environ.clear()
        os.environ.update(saved_env)


def test_quicklook_dbus_and_stale_plugin_shadow_audit(tmp_path):
    from installer_choices import load_pc_profile, pc_profile_extras
    from steps import apps as apps_step

    choices = load_pc_profile()
    extras = pc_profile_extras()
    home, data, cfg, qt_p, qt_q = _populate_complete_install(tmp_path, choices, extras)

    # Remove Quick Look D-Bus activation service & add stale user qt6-plugins shadow.
    service = data / "dbus-1/services/org.gnome.NautilusPreviewer.service"
    service.unlink()
    shadow = data / "mac-tahoe-liquid-kde/qt6-plugins/plasma/applets/org.kde.mac.tahoe.liquid.taskmanager.so"
    shadow.parent.mkdir(parents=True, exist_ok=True)
    shadow.write_bytes(b"stale")
    gm_shadow = data / "mac-tahoe-liquid-kde/qt6-plugins/plasma/applets/org.kde.mac.tahoe.liquid.globalmenu.so"
    gm_shadow.write_bytes(b"stale")

    report = dr.audit_installation(
        home=home, data_home=data, config_home=cfg, qt_plugins=qt_p, qt_qml=qt_q,
        choices=choices, extras=extras, check_system_paths=False,
    )
    assert "apps" in report.features_to_repair
    assert "plasmoids" in report.features_to_repair
    assert "globalmenu" in report.features_to_repair

    # Reinstall Quick Look D-Bus service cleanly and verify uninstall removes it when owned.
    bin_dir = home / ".local/bin"
    apps_step._install_quicklook_dbus_service(bin_dir, data)
    assert service.is_file()
    assert f"Exec={bin_dir / 'mac-tahoe-quicklook'} --service" in service.read_text(encoding="utf-8")
    apps_step.uninstall_tahoe_helpers(home=home, data_home=data)
    assert not service.exists()


def test_missing_embedded_widget_triggers_plasmoids_repair(tmp_path):
    from installer_choices import load_pc_profile, pc_profile_extras

    choices = load_pc_profile()
    extras = pc_profile_extras()
    home, data, cfg, qt_p, qt_q = _populate_complete_install(tmp_path, choices, extras)
    (data / "plasma/plasmoids/com.jaxparrow07.macoswidgets.clock-square/contents/ui/EmbeddedWidget.qml").unlink()

    report = dr.audit_installation(
        home=home, data_home=data, config_home=cfg, qt_plugins=qt_p, qt_qml=qt_q,
        choices=choices, extras=extras, check_system_paths=False,
    )
    assert "plasmoids" in report.features_to_repair
