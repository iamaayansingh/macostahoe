"""Unified Lock Screen and SDDM Login Screen (Apple.Tahoe) installation and sync."""

from __future__ import annotations

import os
import re
import shutil
import sys
from pathlib import Path

from distro import user_service_manager_command
from localization import tr
from steps._helpers import (
    DATA_HOME,
    HOME,
    _as_root,
    cleanup_plasma_shell_override,
    ensure_complete_plasma_shell_package,
    info,
    kw_write,
    offline,
    ok,
    sudo_install_tree,
    sudo_remove,
    warn,
)
from utils import run_user

LOCKSCREEN_DEST = DATA_HOME / "plasma/shells/org.kde.plasma.desktop/contents/lockscreen"
SDDM_THEMES_ROOT = Path("/usr/share/sddm/themes")
SDDM_THEME_DEST = SDDM_THEMES_ROOT / "Apple.Tahoe"
SDDM_CONF_DIR = Path("/etc/sddm.conf.d")
SDDM_SHARED_DIR = Path("/var/lib/sddm-wallpaper")
_SYSTEMD_USER_UNITS = (
    "sddm-clock-sync.path",
    "sddm-clock-sync.service",
    "sddm-wallpaper-sync.path",
    "sddm-wallpaper-sync.service",
    "sddm-wallpaper-sync.timer",
)


def _is_root_capable() -> bool:
    return os.getuid() == 0 or os.geteuid() == 0


def _can_write_system(path: Path) -> bool:
    if _is_root_capable():
        return True
    probe = path
    while not probe.exists() and probe != probe.parent:
        probe = probe.parent
    return probe.exists() and os.access(probe, os.W_OK)


def _write_system_text(dest: Path, text: str) -> bool:
    if not _can_write_system(dest):
        return False
    try:
        if _is_root_capable():
            with _as_root():
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.parent.chmod(0o755)
                tmp = dest.with_name(dest.name + ".mttkde-tmp")
                tmp.write_text(text, encoding="utf-8")
                tmp.chmod(0o644)
                os.replace(tmp, dest)
        else:
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.parent.chmod(0o755)
            tmp = dest.with_name(dest.name + ".mttkde-tmp")
            tmp.write_text(text, encoding="utf-8")
            tmp.chmod(0o644)
            os.replace(tmp, dest)
        return True
    except OSError as exc:
        warn(f"{dest}: {exc}")
        return False


def _set_sddm_theme_conf(theme_name: str) -> None:
    conf = SDDM_CONF_DIR / "kde_settings.conf"
    if not _can_write_system(SDDM_CONF_DIR):
        return
    if conf.is_file():
        raw = conf.read_text(encoding="utf-8", errors="replace")
        if re.search(r"(?m)^\[Theme\]\s*$", raw):
            if re.search(r"(?ms)^\[Theme\].*?^Current=.*$", raw):
                updated = re.sub(
                    r"(?ms)(^\[Theme\].*?^Current=)[^\n]*",
                    lambda m: f"{m.group(1)}{theme_name}",
                    raw,
                    count=1,
                )
            else:
                updated = re.sub(
                    r"(?m)^\[Theme\]\s*$",
                    f"[Theme]\nCurrent={theme_name}",
                    raw,
                    count=1,
                )
        else:
            updated = raw.rstrip() + f"\n\n[Theme]\nCurrent={theme_name}\n"
        _write_system_text(conf, updated)
    elif theme_name:
        _write_system_text(
            conf,
            "[Autologin]\nRelogin=false\nSession=\nUser=\n\n"
            f"[Theme]\nCurrent={theme_name}\n\n"
            "[Users]\nMaximumUid=60000\nMinimumUid=1000\n",
        )

    wayland_conf = SDDM_CONF_DIR / "wayland.conf"
    if theme_name and not wayland_conf.exists():
        _write_system_text(
            wayland_conf,
            "[General]\nDisplayServer=wayland\n"
            "GreeterEnvironment=QT_WAYLAND_SHELL_INTEGRATION=layer-shell\n\n"
            "[Wayland]\n"
            "CompositorCommand=kwin_wayland --drm --no-lockscreen --no-global-shortcuts --locale1\n",
        )


def _prepare_shared_wallpaper_dir() -> None:
    if not _can_write_system(SDDM_SHARED_DIR):
        return
    uid = os.geteuid()
    gid = os.getegid()
    try:
        if _is_root_capable():
            with _as_root():
                SDDM_SHARED_DIR.mkdir(parents=True, exist_ok=True)
                SDDM_SHARED_DIR.chmod(0o755)
                os.chown(SDDM_SHARED_DIR, uid, gid)
                for child in SDDM_SHARED_DIR.iterdir():
                    if not child.is_symlink():
                        os.chown(child, uid, gid)
                        child.chmod(0o644)
        else:
            SDDM_SHARED_DIR.mkdir(parents=True, exist_ok=True)
            SDDM_SHARED_DIR.chmod(0o755)
    except OSError as exc:
        warn(f"{SDDM_SHARED_DIR}: {exc}")


def _install_lockscreen() -> None:
    src = offline("lockscreen")
    if not src.is_dir():
        return
    ensure_complete_plasma_shell_package(DATA_HOME)
    LOCKSCREEN_DEST.mkdir(parents=True, exist_ok=True)
    copied = 0
    for item in src.rglob("*"):
        if not item.is_file():
            continue
        rel = item.relative_to(src)
        if rel.name == "README.md" or rel.name.endswith(".bak"):
            continue
        target = LOCKSCREEN_DEST / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(item, target)
        target.chmod(0o644)
        copied += 1
    if copied:
        ok(tr("Lock Screen UI installed (using PC user account)"))

    # Match Tahoe lock screen typography defaults without touching custom user color unless unset.
    kw_write("--file", "kscreenlockerrc", "--group", "Greeter", "--key", "WallpaperPlugin", "org.kde.image")
    for key, val in (
        ("timeColor", "auto"),
        ("timeFontStyle", "0"),
        ("timeFrost", "14"),
        ("timeOpacity", "100"),
        ("timeFormat", "tahoe"),
        ("pillFrost", "35"),
    ):
        kw_write("--file", "kscreenlockerrc", "--group", "Greeter", "--group", "LnF", "--group", "General", "--key", key, val)


def _install_sddm_sync_helpers() -> None:
    sddm_offline = offline("sddm")
    bin_src = sddm_offline / "bin"
    bin_dir = HOME / ".local/bin"
    bin_dir.mkdir(parents=True, exist_ok=True)
    for name in ("sddm-clock-sync", "sddm-wallpaper-sync"):
        src = bin_src / name
        if src.is_file():
            dst = bin_dir / name
            shutil.copy2(src, dst)
            dst.chmod(0o755)

    unit_src = sddm_offline / "systemd"
    config_home = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
    unit_dst = config_home / "systemd/user"
    unit_dst.mkdir(parents=True, exist_ok=True)
    for unit_name in _SYSTEMD_USER_UNITS:
        src = unit_src / unit_name
        if src.is_file():
            dst = unit_dst / unit_name
            shutil.copy2(src, dst)
            dst.chmod(0o644)

    if HOME == Path.home():
        if cmd := user_service_manager_command("daemon-reload"):
            run_user(cmd, check=False, capture_output=True)
        for active_unit in ("sddm-clock-sync.path", "sddm-wallpaper-sync.path", "sddm-wallpaper-sync.timer"):
            if cmd := user_service_manager_command("enable", "--now", active_unit):
                run_user(cmd, check=False, capture_output=True)

        sync_lockscreen_and_sddm()
        ok(tr("Lock Screen & SDDM Login Screen sync enabled"))


def sync_lockscreen_and_sddm() -> None:
    """Sync the active desktop wallpaper and clock settings to Lock Screen (kscreenlockerrc) and SDDM."""
    if HOME != Path.home():
        return
    import json

    bin_dir = HOME / ".local/bin"
    for script_name in ("sddm-wallpaper-sync", "sddm-clock-sync"):
        script = bin_dir / script_name
        if script.is_file():
            run_user([sys.executable, str(script)], check=False, capture_output=True, timeout=15)

    wp_path: Path | None = None
    state_file = HOME / ".local/state/sddm-wallpaper-sync/state.json"
    try:
        if state_file.is_file():
            state = json.loads(state_file.read_text(encoding="utf-8"))
            if state.get("kind") == "file":
                candidate = Path(state.get("path", ""))
                if candidate.is_file():
                    wp_path = candidate
    except (OSError, ValueError):
        wp_path = None
    if wp_path is None:
        fallback = HOME / ".local/share/sddm-wallpaper/current"
        if fallback.is_file():
            wp_path = fallback

    if wp_path is not None:
        kw_write("--file", "kscreenlockerrc", "--group", "Greeter", "--key", "WallpaperPlugin", "org.kde.image")
        kw_write(
            "--file", "kscreenlockerrc",
            "--group", "Greeter", "--group", "Wallpaper", "--group", "org.kde.image", "--group", "General",
            "--key", "Image", str(wp_path),
        )
        system_target = SDDM_SHARED_DIR / "current"
        if _can_write_system(SDDM_SHARED_DIR) and not system_target.is_file():
            try:
                data = wp_path.read_bytes()
                if _is_root_capable():
                    with _as_root():
                        SDDM_SHARED_DIR.mkdir(parents=True, exist_ok=True)
                        SDDM_SHARED_DIR.chmod(0o755)
                        tmp = system_target.with_name("current.mttkde-tmp")
                        tmp.write_bytes(data)
                        tmp.chmod(0o644)
                        os.replace(tmp, system_target)
                else:
                    SDDM_SHARED_DIR.mkdir(parents=True, exist_ok=True)
                    tmp = system_target.with_name("current.mttkde-tmp")
                    tmp.write_bytes(data)
                    tmp.chmod(0o644)
                    os.replace(tmp, system_target)
            except OSError:
                pass


def install() -> None:
    _install_lockscreen()
    theme_src = offline("sddm", "Apple.Tahoe")
    if theme_src.is_dir() and _can_write_system(SDDM_THEMES_ROOT):
        if _is_root_capable():
            installed_theme = sudo_install_tree(
                theme_src,
                SDDM_THEME_DEST,
                tr("Apple.Tahoe SDDM login theme installed"),
                directory_root=SDDM_THEMES_ROOT,
            )
        else:
            SDDM_THEMES_ROOT.mkdir(parents=True, exist_ok=True)
            shutil.copytree(theme_src, SDDM_THEME_DEST, dirs_exist_ok=True)
            installed_theme = True
        if installed_theme:
            _set_sddm_theme_conf("Apple.Tahoe")
    elif not _can_write_system(SDDM_THEMES_ROOT):
        info(tr("Skipping system SDDM theme install (no root privileges)"))
    _prepare_shared_wallpaper_dir()
    _install_sddm_sync_helpers()


def uninstall() -> None:
    config_home = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
    for active_unit in ("sddm-clock-sync.path", "sddm-wallpaper-sync.path", "sddm-wallpaper-sync.timer"):
        if cmd := user_service_manager_command("disable", "--now", active_unit):
            run_user(cmd, check=False, capture_output=True)
    for unit_name in _SYSTEMD_USER_UNITS:
        (config_home / "systemd/user" / unit_name).unlink(missing_ok=True)
    if cmd := user_service_manager_command("daemon-reload"):
        run_user(cmd, check=False, capture_output=True)

    for name in ("sddm-clock-sync", "sddm-wallpaper-sync"):
        (HOME / ".local/bin" / name).unlink(missing_ok=True)

    if (LOCKSCREEN_DEST / "LockScreenUi.qml").is_file() or (LOCKSCREEN_DEST / "TahoeClock.qml").is_file():
        shutil.rmtree(LOCKSCREEN_DEST, ignore_errors=True)
        ok(tr("Lock Screen override removed"))
    cleanup_plasma_shell_override(DATA_HOME)

    if shutil.which("kwriteconfig6"):
        for key in ("timeColor", "timeFontStyle", "timeFrost", "timeOpacity", "timeFormat", "pillFrost"):
            run_user(
                ["kwriteconfig6", "--file", "kscreenlockerrc", "--group", "Greeter", "--group", "LnF", "--group", "General", "--key", key, "--delete"],
                check=False, capture_output=True,
            )

    if _can_write_system(SDDM_THEMES_ROOT):
        if _is_root_capable():
            sudo_remove(SDDM_THEME_DEST, "Apple.Tahoe SDDM login theme")
        else:
            shutil.rmtree(SDDM_THEME_DEST, ignore_errors=True)
        conf = SDDM_CONF_DIR / "kde_settings.conf"
        if conf.is_file() and "Current=Apple.Tahoe" in conf.read_text(encoding="utf-8", errors="replace"):
            _set_sddm_theme_conf("")
