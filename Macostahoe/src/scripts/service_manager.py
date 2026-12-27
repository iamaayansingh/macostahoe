#!/usr/bin/env python3
"""Service & Startup Manager + Idle RAM/CPU Optimizer GUI & CLI."""

from __future__ import annotations

import argparse
import configparser
from dataclasses import dataclass, field
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import time
from typing import Callable

import psutil

from distro import (
    system_service_manager_command,
    system_service_toggle_shell,
    user_service_manager_command,
)

ESSENTIAL_UNITS = {
    "dbus.service",
    "dbus-broker.service",
    "systemd-journald.service",
    "systemd-logind.service",
    "systemd-udevd.service",
    "systemd-oomd.service",
    "systemd-timesyncd.service",
    "systemd-userdbd.service",
    "networkmanager.service",
    "wpa_supplicant.service",
    "networking.service",
    "polkit.service",
    "upower.service",
    "udisks2.service",
    "rtkit-daemon.service",
    "sddm.service",
    "plasma-kwin_wayland.service",
    "plasma-plasmashell.service",
    "plasma-ksmserver.service",
    "plasma-kded6.service",
    "plasma-polkit-agent.service",
    "plasma-powerdevil.service",
    "plasma-kcminit.service",
    "pipewire.service",
    "pipewire-pulse.service",
    "wireplumber.service",
    "dconf.service",
    "ksecretd.service",
}

ESSENTIAL_PREFIXES = (
    "user@",
    "getty@",
    "plasma-kwin",
    "dbus-:",
)

SAFE_TO_DISABLE_UNITS = {
    "mttkde-local-model.service",
    "ollama.service",
    "obex.service",
    "mpris-proxy.service",
    "cuslog-autosync.service",
    "ram-cleaner-auto.timer",
    "ram-cleaner-auto.service",
    "sddm-wallpaper-sync.path",
    "sddm-wallpaper-sync.timer",
    "sddm-wallpaper-sync.service",
    "at-spi-dbus-bus.service",
    "plasma-kaccess.service",
    "xdg-document-portal.service",
    "xdg-permission-store.service",
    "gvfs-daemon.service",
    "gvfs-metadata.service",
    "gnome-keyring-daemon.service",
    "gcr-ssh-agent.service",
    "ssh-agent.service",
    "kdeconnectd.service",
    "kde-baloo.service",
    "plasma-baloorunner.service",
    "localsearch-3.service",
    "localsearch-control-3.service",
    "localsearch-writeback-3.service",
    "evolution-addressbook-factory.service",
    "evolution-alarm-notify.service",
    "evolution-calendar-factory.service",
    "evolution-source-registry.service",
    "drkonqi-coredump-cleanup.service",
    "drkonqi-coredump-cleanup.timer",
    "drkonqi-coredump-launcher.socket",
    "drkonqi-coredump-pickup.service",
    "drkonqi-sentry-postman.path",
    "drkonqi-sentry-postman.timer",
    "bluetooth.service",
    "avahi-daemon.service",
    "avahi-daemon.socket",
    "bolt.service",
    "cron.service",
    "cups.service",
    "cups.path",
    "cups-browsed.service",
    "modemmanager.service",
    "haveged.service",
    "accounts-daemon.service",
    "nvidia-persistenced.service",
    "chkrootkit.timer",
    "lynis.timer",
    "geoipupdate.timer",
    "sysstat-collect.timer",
    "sysstat-rotate.timer",
    "sysstat-summary.timer",
    "plocate-updatedb.timer",
    "man-db.timer",
}

SAFE_TO_DISABLE_AUTOSTART = {
    "baloo_file.desktop",
    "blueman.desktop",
    "geoclue-demo-agent.desktop",
    "kali-vboxclient.desktop",
    "kup-daemon.desktop",
    "localsearch-3.desktop",
    "mac-tahoe-update-notifications.desktop",
    "nvidia-settings-autostart.desktop",
    "org.gnome.Evolution-alarm-notify.desktop",
    "org.kde.discover.notifier.desktop",
    "org.kde.kdeconnect.daemon.desktop",
    "onboard-autostart.desktop",
    "orca-autostart.desktop",
    "kaccess.desktop",
}

IDLE_CLEANUP_USER_UNITS = (
    "mttkde-local-model.service",
    "obex.service",
    "mpris-proxy.service",
    "xdg-document-portal.service",
    "xdg-permission-store.service",
    "gvfs-metadata.service",
)


@dataclass
class ServiceItem:
    """Normalized entry for a systemd user/system unit or XDG autostart app."""

    id: str
    name: str
    kind: str  # "user_service" | "system_service" | "autostart"
    description: str
    enabled_state: str
    is_enabled: bool
    is_running: bool
    active_state: str
    safety: str  # "essential" | "safe_to_disable" | "optional"
    pids: list[int] = field(default_factory=list)
    rss_mb: float = 0.0
    cpu_pct: float = 0.0
    source_path: str = ""
    can_toggle: bool = True
    exec_cmd: str = ""

    @property
    def scope_label(self) -> str:
        return {
            "user_service": "User Service",
            "system_service": "System Service",
            "autostart": "Startup App",
        }.get(self.kind, self.kind)


def classify_safety(unit_id: str, kind: str) -> str:
    """Return safety level for disabling a unit or autostart entry."""
    lower = unit_id.lower()
    if kind == "autostart":
        if lower in SAFE_TO_DISABLE_AUTOSTART:
            return "safe_to_disable"
        if lower in {"org.kde.plasmashell.desktop", "polkit-kde-authentication-agent-1.desktop", "powerdevil.desktop"}:
            return "essential"
        return "optional"

    if lower in ESSENTIAL_UNITS or any(lower.startswith(p) for p in ESSENTIAL_PREFIXES):
        return "essential"
    if lower in SAFE_TO_DISABLE_UNITS or lower.startswith("drkonqi-"):
        return "safe_to_disable"
    return "optional"


def _read_proc_cgroup_unit(pid: int) -> str:
    """Extract the most specific systemd unit name from /proc/<pid>/cgroup."""
    try:
        raw = Path(f"/proc/{pid}/cgroup").read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""
    for line in raw.splitlines():
        parts = line.split(":", 2)
        if len(parts) != 3:
            continue
        cgroup_path = parts[2]
        for segment in reversed(cgroup_path.split("/")):
            if segment.endswith((".service", ".timer")):
                return segment
    return ""


def collect_process_usage() -> tuple[dict[str, dict], dict[str, dict]]:
    """Map live PIDs -> systemd unit names and executable basenames."""
    by_unit: dict[str, dict] = {}
    by_exe: dict[str, dict] = {}

    for proc in psutil.process_iter(["pid", "name", "cmdline", "memory_info"]):
        try:
            pid = proc.info["pid"]
            rss_mb = (proc.info["memory_info"].rss if proc.info["memory_info"] else 0) / (1024**2)
            cpu_pct = proc.cpu_percent(interval=None)
            unit = _read_proc_cgroup_unit(pid)
            if unit:
                bucket = by_unit.setdefault(unit, {"pids": [], "rss_mb": 0.0, "cpu_pct": 0.0})
                bucket["pids"].append(pid)
                bucket["rss_mb"] += rss_mb
                bucket["cpu_pct"] += cpu_pct

            cmdline = proc.info.get("cmdline") or []
            exe_names = set()
            if proc.info.get("name"):
                exe_names.add(proc.info["name"].lower())
            if cmdline:
                first_base = os.path.basename(cmdline[0]).lower()
                if first_base:
                    exe_names.add(first_base)
                if first_base.startswith("python") and len(cmdline) > 1:
                    exe_names.add(os.path.basename(cmdline[1]).lower())
            for exe in exe_names:
                eb = by_exe.setdefault(exe, {"pids": [], "rss_mb": 0.0, "cpu_pct": 0.0})
                if pid not in eb["pids"]:
                    eb["pids"].append(pid)
                    eb["rss_mb"] += rss_mb
                    eb["cpu_pct"] += cpu_pct
        except (psutil.NoSuchProcess, psutil.AccessDenied, OSError):
            continue

    return by_unit, by_exe


def collect_telemetry() -> dict[str, float]:
    """Read current RAM, swap, /tmp tmpfs, and CPU telemetry cleanly."""
    vm = psutil.virtual_memory()
    cpu_pct = psutil.cpu_percent(interval=None)

    meminfo: dict[str, int] = {}
    try:
        for line in Path("/proc/meminfo").read_text(encoding="utf-8").splitlines():
            if ":" not in line:
                continue
            key, rest = line.split(":", 1)
            fields = rest.strip().split()
            if fields and fields[0].isdigit():
                meminfo[key] = int(fields[0]) * 1024
    except OSError:
        pass

    tmp_used_gb = 0.0
    try:
        st = os.statvfs("/tmp")
        tmp_used_gb = max(0, (st.f_blocks - st.f_bavail) * st.f_frsize) / (1024**3)
    except OSError:
        pass

    return {
        "total_gb": vm.total / (1024**3),
        "used_gb": vm.used / (1024**3),
        "available_gb": vm.available / (1024**3),
        "shared_gb": vm.shared / (1024**3),
        "anon_gb": meminfo.get("AnonPages", 0) / (1024**3),
        "slab_unreclaim_gb": meminfo.get("SUnreclaim", 0) / (1024**3),
        "tmp_used_gb": tmp_used_gb,
        "cpu_pct": cpu_pct,
    }


def _run_unit_list(scope: str, subcommand: list[str]) -> str:
    builder = user_service_manager_command if scope == "user" else system_service_manager_command
    cmd = builder(*subcommand, "--type=service", "--type=timer", "--no-pager", "--plain", "--no-legend")
    if not cmd:
        return ""
    proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    return proc.stdout if proc.returncode == 0 else ""


def parse_systemd_units(
    unit_files_text: str,
    units_text: str,
    *,
    kind: str,
    proc_by_unit: dict[str, dict] | None = None,
) -> list[ServiceItem]:
    """Combine `list-unit-files` and `list-units --all` outputs into ServiceItem objects."""
    proc_by_unit = proc_by_unit or {}
    file_states: dict[str, str] = {}
    for raw in unit_files_text.splitlines():
        line = raw.strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) >= 2:
            file_states[parts[0]] = parts[1]

    runtime: dict[str, tuple[str, str, str]] = {}
    for raw in units_text.splitlines():
        line = raw.strip()
        if not line:
            continue
        parts = line.split(None, 4)
        if len(parts) >= 4:
            unit = parts[0]
            active = parts[2]
            sub = parts[3]
            desc = parts[4] if len(parts) >= 5 else unit
            runtime[unit] = (active, sub, desc)

    all_ids = sorted(set(file_states) | set(runtime))
    items: list[ServiceItem] = []
    for unit_id in all_ids:
        if "@." in unit_id or unit_id.startswith(("app-", "user@", "user-runtime-dir@", "dbus-:")):
            continue
        state = file_states.get(unit_id, "transient" if unit_id in runtime else "static")
        active, sub, desc = runtime.get(unit_id, ("inactive", "dead", unit_id))
        is_enabled = state in {"enabled", "enabled-runtime", "alias", "indirect"}
        is_running = active == "active" and sub in {"running", "waiting", "listening"}
        pinfo = proc_by_unit.get(unit_id, {})
        items.append(
            ServiceItem(
                id=unit_id,
                name=unit_id.rsplit(".", 1)[0],
                kind=kind,
                description=desc,
                enabled_state=state,
                is_enabled=is_enabled,
                is_running=is_running,
                active_state=f"{active} ({sub})" if active != "inactive" else "stopped",
                safety=classify_safety(unit_id, kind),
                pids=list(pinfo.get("pids", [])),
                rss_mb=float(pinfo.get("rss_mb", 0.0)),
                cpu_pct=float(pinfo.get("cpu_pct", 0.0)),
                can_toggle=True,
            )
        )
    return items


def collect_autostart_apps(
    proc_by_exe: dict[str, dict] | None = None,
    *,
    system_dir: Path | None = None,
    user_dir: Path | None = None,
) -> list[ServiceItem]:
    """Read XDG autostart entries honoring ~/.config/autostart overrides."""
    proc_by_exe = proc_by_exe or {}
    sys_autostart = system_dir or Path("/etc/xdg/autostart")
    usr_autostart = user_dir or (Path.home() / ".config/autostart")

    merged: dict[str, tuple[Path, Path | None]] = {}
    if sys_autostart.is_dir():
        for p in sorted(sys_autostart.glob("*.desktop")):
            merged[p.name] = (p, None)
    if usr_autostart.is_dir():
        for p in sorted(usr_autostart.glob("*.desktop")):
            sys_p = merged[p.name][0] if p.name in merged else p
            merged[p.name] = (sys_p, p)

    items: list[ServiceItem] = []
    for filename, (base_path, override_path) in sorted(merged.items()):
        cfg = configparser.RawConfigParser(interpolation=None, strict=False)
        cfg.optionxform = str
        read_order = [str(base_path)]
        if override_path is not None and override_path != base_path:
            read_order.append(str(override_path))
        try:
            cfg.read(read_order, encoding="utf-8")
        except (configparser.Error, OSError):
            continue
        if not cfg.has_section("Desktop Entry"):
            continue
        sec = cfg["Desktop Entry"]
        only_show = sec.get("OnlyShowIn", "")
        if only_show and "KDE" not in only_show.split(";") and override_path is None:
            continue

        hidden = sec.get("Hidden", "false").strip().lower() == "true"
        name = sec.get("Name", filename.removesuffix(".desktop")).strip()
        comment = sec.get("Comment", sec.get("Exec", filename)).strip()
        exec_line = sec.get("Exec", "").strip()
        exe_key = ""
        if exec_line:
            try:
                tokens = shlex.split(exec_line)
                if tokens:
                    exe_key = os.path.basename(tokens[0]).lower()
                    if exe_key.startswith("python") and len(tokens) > 1:
                        exe_key = os.path.basename(tokens[1]).lower()
            except ValueError:
                exe_key = os.path.basename(exec_line.split()[0]).lower()

        pinfo = proc_by_exe.get(exe_key, {}) if exe_key else {}
        pids = list(pinfo.get("pids", []))
        is_running = bool(pids)
        items.append(
            ServiceItem(
                id=filename,
                name=name or filename,
                kind="autostart",
                description=comment or filename,
                enabled_state="disabled" if hidden else "enabled",
                is_enabled=not hidden,
                is_running=is_running,
                active_state="running" if is_running else "stopped",
                safety=classify_safety(filename, "autostart"),
                pids=pids,
                rss_mb=float(pinfo.get("rss_mb", 0.0)),
                cpu_pct=float(pinfo.get("cpu_pct", 0.0)),
                source_path=str(override_path or base_path),
                can_toggle=True,
                exec_cmd=exec_line,
            )
        )
    return items


def collect_all_services() -> list[ServiceItem]:
    """Collect user services, system services, and autostart applications."""
    proc_by_unit, proc_by_exe = collect_process_usage()
    user_items = parse_systemd_units(
        _run_unit_list("user", ["list-unit-files"]),
        _run_unit_list("user", ["list-units", "--all"]),
        kind="user_service",
        proc_by_unit=proc_by_unit,
    )
    sys_items = parse_systemd_units(
        _run_unit_list("system", ["list-unit-files"]),
        _run_unit_list("system", ["list-units", "--all"]),
        kind="system_service",
        proc_by_unit=proc_by_unit,
    )
    auto_items = collect_autostart_apps(proc_by_exe=proc_by_exe)
    return user_items + auto_items + sys_items


def set_autostart_enabled(
    item: ServiceItem,
    enable: bool,
    *,
    system_dir: Path | None = None,
    user_dir: Path | None = None,
) -> tuple[bool, str]:
    """Enable or disable an XDG autostart entry in ~/.config/autostart."""
    sys_dir = system_dir or Path("/etc/xdg/autostart")
    usr_dir = user_dir or (Path.home() / ".config/autostart")
    usr_dir.mkdir(parents=True, exist_ok=True)
    target = usr_dir / item.id
    sys_src = sys_dir / item.id

    lines: list[str] = []
    if target.is_file():
        lines = target.read_text(encoding="utf-8", errors="replace").splitlines()
    elif sys_src.is_file():
        lines = [f"[Desktop Entry]", f"Type=Application", f"Name={item.name}"]
    else:
        lines = [f"[Desktop Entry]", f"Type=Application", f"Name={item.name}"]
        if item.exec_cmd:
            lines.append(f"Exec={item.exec_cmd}")

    new_lines: list[str] = []
    found_hidden = False
    for line in lines:
        if line.strip().lower().startswith("hidden="):
            new_lines.append("Hidden=false" if enable else "Hidden=true")
            found_hidden = True
        else:
            new_lines.append(line)
    if not found_hidden:
        new_lines.append("Hidden=false" if enable else "Hidden=true")

    target.write_text("\n".join(new_lines) + "\n", encoding="utf-8")

    if not enable and item.pids:
        for pid in item.pids:
            try:
                psutil.Process(pid).terminate()
            except (psutil.NoSuchProcess, psutil.AccessDenied):
                pass
    return True, f"{item.name} {'enabled' if enable else 'disabled'}."


def toggle_service_startup(
    item: ServiceItem,
    enable: bool,
    *,
    runner: Callable[..., subprocess.CompletedProcess] = subprocess.run,
) -> tuple[bool, str]:
    """Enable or disable a systemd user/system unit or autostart entry."""
    if item.kind == "autostart":
        return set_autostart_enabled(item, enable)

    if item.kind == "user_service":
        if enable:
            for args in (("unmask", item.id),):
                if cmd := user_service_manager_command(*args):
                    runner(cmd, capture_output=True, text=True, check=False)
            enable_cmd = user_service_manager_command("enable", "--now", item.id)
            if not enable_cmd:
                return False, "No supported user service manager active."
            res = runner(enable_cmd, capture_output=True, text=True, check=False)
            if res.returncode != 0:
                start_cmd = user_service_manager_command("start", item.id)
                start_res = runner(start_cmd, capture_output=True, text=True, check=False) if start_cmd else res
                if start_res.returncode != 0:
                    msg = (res.stderr or start_res.stderr or res.stdout).strip()
                    return False, msg or f"Failed to enable {item.id}"
            return True, f"Enabled & started {item.id}."

        disable_cmd = user_service_manager_command("disable", "--now", item.id)
        is_enabled_cmd = user_service_manager_command("is-enabled", item.id)
        if not disable_cmd or not is_enabled_cmd:
            return False, "No supported user service manager active."
        res = runner(disable_cmd, capture_output=True, text=True, check=False)
        chk = runner(is_enabled_cmd, capture_output=True, text=True, check=False)
        state = (chk.stdout or "").strip()
        if state in {"enabled", "enabled-runtime", "indirect", "static"} or "global" in (res.stderr or "").lower():
            m_cmd = user_service_manager_command("mask", "--now", item.id)
            m_res = runner(m_cmd, capture_output=True, text=True, check=False) if m_cmd else res
            if m_res.returncode != 0:
                return False, (m_res.stderr or m_res.stdout).strip() or f"Failed to mask {item.id}"
        elif stop_cmd := user_service_manager_command("stop", item.id):
            runner(stop_cmd, capture_output=True, text=True, check=False)
        return True, f"Disabled & stopped {item.id}."

    if item.kind == "system_service":
        if not shutil.which("pkexec"):
            return False, "PolicyKit (`pkexec`) is required to toggle system-wide services."
        script = system_service_toggle_shell(item.id, enable)
        if not script:
            return False, "No supported system service manager active."
        res = runner(["pkexec", "sh", "-c", script], capture_output=True, text=True, check=False)
        if res.returncode != 0:
            err = (res.stderr or res.stdout).strip()
            return False, err or f"Cancelled or failed updating {item.id}"
        return True, f"{'Enabled' if enable else 'Disabled'} {item.id}."

    return False, f"Unknown service kind: {item.kind}"


def toggle_service_runtime(
    item: ServiceItem,
    start: bool,
    *,
    runner: Callable[..., subprocess.CompletedProcess] = subprocess.run,
) -> tuple[bool, str]:
    """Start or stop a running service immediately without altering boot preset."""
    if item.kind == "autostart":
        if start:
            if not item.exec_cmd:
                return False, f"No Exec command found for {item.name}."
            try:
                args = shlex.split(item.exec_cmd)
                subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
                return True, f"Started {item.name}."
            except OSError as exc:
                return False, str(exc)
        killed = 0
        for pid in item.pids:
            try:
                psutil.Process(pid).terminate()
                killed += 1
            except (psutil.NoSuchProcess, psutil.AccessDenied):
                pass
        return (True, f"Stopped {item.name}.") if killed else (False, f"No active process to stop for {item.name}.")

    action = "start" if start else "stop"
    if item.kind == "user_service":
        cmd = user_service_manager_command(action, item.id)
        if not cmd:
            return False, "No supported user service manager active."
        res = runner(cmd, capture_output=True, text=True, check=False)
        if res.returncode != 0:
            return False, (res.stderr or res.stdout).strip() or f"Failed to {action} {item.id}"
        return True, f"{'Started' if start else 'Stopped'} {item.id}."

    if item.kind == "system_service":
        if not shutil.which("pkexec"):
            return False, "PolicyKit (`pkexec`) is required for system services."
        cmd = system_service_manager_command(action, item.id)
        if not cmd:
            return False, "No supported system service manager active."
        res = runner(["pkexec", *cmd], capture_output=True, text=True, check=False)
        if res.returncode != 0:
            return False, (res.stderr or res.stdout).strip() or f"Failed to {action} {item.id}"
        return True, f"{'Started' if start else 'Stopped'} {item.id}."

    return False, f"Unsupported service type: {item.kind}"


def cleanup_stale_user_tmpfs(*, tmp_root: Path = Path("/tmp"), min_age_seconds: int = 300) -> float:
    """Remove stale pytest/mttkde tmpfs directories owned by current user; returns MB freed."""
    uid = os.getuid()
    now = time.time()
    freed_bytes = 0
    user_name = os.environ.get("USER") or ""
    patterns = (f"pytest-of-{user_name}", "mttkde-leak-*", "globalmenu-popup-test-*")

    for pat in patterns:
        if not pat or pat == "pytest-of-":
            continue
        for entry in tmp_root.glob(pat):
            try:
                st = entry.lstat()
                if st.st_uid != uid:
                    continue
                if pat != f"pytest-of-{user_name}" and (now - st.st_mtime) < min_age_seconds:
                    continue
                if entry.is_dir():
                    for root, _, files in os.walk(entry):
                        for fn in files:
                            try:
                                freed_bytes += os.lstat(os.path.join(root, fn)).st_size
                            except OSError:
                                pass
                    shutil.rmtree(entry, ignore_errors=True)
                elif entry.is_file():
                    freed_bytes += st.st_size
                    entry.unlink(missing_ok=True)
            except OSError:
                continue
    return freed_bytes / (1024**2)


def optimize_idle_memory(*, include_root: bool = False) -> tuple[bool, str]:
    """Perform safe idle RAM & CPU cleanup and return summary."""
    before = collect_telemetry()
    freed_tmp_mb = cleanup_stale_user_tmpfs()

    stopped_units: list[str] = []
    for unit in IDLE_CLEANUP_USER_UNITS:
        is_act_cmd = user_service_manager_command("is-active", unit)
        stop_cmd = user_service_manager_command("stop", unit)
        if not is_act_cmd or not stop_cmd:
            continue
        chk = subprocess.run(is_act_cmd, capture_output=True, text=True, check=False)
        if chk.stdout.strip() == "active":
            res = subprocess.run(stop_cmd, capture_output=True, text=True, check=False)
            if res.returncode == 0:
                stopped_units.append(unit)

    reaped_kio = 0
    now = time.time()
    for proc in psutil.process_iter(["pid", "name", "create_time", "uids"]):
        try:
            uids = proc.info.get("uids")
            if uids is None or uids.real != os.getuid():
                continue
            if (proc.info.get("name") or "") != "kioworker":
                continue
            if now - (proc.info.get("create_time") or now) < 300:
                continue
            if proc.cpu_percent(interval=None) > 0.5:
                continue
            proc.terminate()
            reaped_kio += 1
        except (psutil.NoSuchProcess, psutil.AccessDenied):
            pass

    if include_root and shutil.which("pkexec"):
        subprocess.run(
            [
                "pkexec",
                "sh",
                "-c",
                "pkill -f sddm-greeter || true; sync; echo 3 > /proc/sys/vm/drop_caches; echo 1 > /proc/sys/vm/compact_memory",
            ],
            capture_output=True,
            text=True,
            check=False,
        )

    after = collect_telemetry()
    delta_gb = max(0.0, before["used_gb"] - after["used_gb"])
    parts = [f"Used RAM: {before['used_gb']:.2f} GB -> {after['used_gb']:.2f} GB (freed {delta_gb:.2f} GB)"]
    if freed_tmp_mb > 1.0:
        parts.append(f"/tmp tmpfs cleaned: {freed_tmp_mb:.0f} MB")
    if stopped_units:
        parts.append(f"Stopped idle services: {', '.join(stopped_units)}")
    if reaped_kio:
        parts.append(f"Reaped {reaped_kio} idle kioworker(s)")
    return True, " | ".join(parts)


def launch_gui() -> int:
    """Start the PyQt6 Service & Startup Manager window."""
    from PyQt6.QtCore import QObject, QThread, QTimer, Qt, pyqtSignal
    from PyQt6.QtGui import QColor, QFont
    from PyQt6.QtWidgets import (
        QAbstractItemView,
        QApplication,
        QCheckBox,
        QComboBox,
        QFrame,
        QHBoxLayout,
        QHeaderView,
        QLabel,
        QLineEdit,
        QMessageBox,
        QPushButton,
        QTableWidget,
        QTableWidgetItem,
        QVBoxLayout,
        QWidget,
    )

    class Worker(QObject):
        finished = pyqtSignal(object)

        def __init__(self, fn):
            super().__init__()
            self.fn = fn

        def run(self):
            try:
                self.finished.emit((True, self.fn()))
            except Exception as exc:  # noqa: BLE001
                self.finished.emit((False, str(exc)))

    class ServiceManagerWindow(QWidget):
        def __init__(self):
            super().__init__()
            self.setWindowTitle("Liquid KDE — Service & Startup Manager")
            self.resize(1060, 680)
            self._items: list[ServiceItem] = []
            self._threads: list[QThread] = []
            psutil.cpu_percent(interval=None)

            root = QVBoxLayout(self)
            root.setContentsMargins(16, 16, 16, 16)
            root.setSpacing(12)

            # Live telemetry card
            header_card = QFrame()
            header_card.setObjectName("telemetryCard")
            header_card.setStyleSheet(
                "#telemetryCard { border: 1px solid rgba(128,128,128,0.28); border-radius: 12px; padding: 8px; }"
            )
            hl = QHBoxLayout(header_card)
            hl.setContentsMargins(14, 10, 14, 10)
            hl.setSpacing(14)

            self.ram_label = QLabel("RAM: ...")
            self.ram_label.setFont(QFont("", 10, QFont.Weight.DemiBold))
            self.cpu_label = QLabel("CPU: ...")
            self.cpu_label.setFont(QFont("", 10, QFont.Weight.DemiBold))
            self.root_cleanup_cb = QCheckBox("Also clean root caches & leaked greeter (pkexec)")

            self.opt_btn = QPushButton("Optimize Idle Memory")
            self.opt_btn.clicked.connect(self.on_optimize_idle)
            self.disable_bloat_btn = QPushButton("Disable Safe Idle Services")
            self.disable_bloat_btn.clicked.connect(self.on_disable_safe_bloat)
            self.refresh_btn = QPushButton("Refresh")
            self.refresh_btn.clicked.connect(self.refresh_all)

            hl.addWidget(self.ram_label, 2)
            hl.addWidget(self.cpu_label, 1)
            hl.addWidget(self.root_cleanup_cb)
            hl.addWidget(self.disable_bloat_btn)
            hl.addWidget(self.opt_btn)
            hl.addWidget(self.refresh_btn)
            root.addWidget(header_card)

            # Filter & sort bar
            filters = QHBoxLayout()
            filters.setSpacing(8)
            self.search_input = QLineEdit()
            self.search_input.setPlaceholderText("Search services, descriptions, or startup apps...")
            self.search_input.textChanged.connect(self.apply_filters)

            self.category_combo = QComboBox()
            for val, text in (
                ("all", "All Services & Apps"),
                ("running", "Running Now"),
                ("safe_to_disable", "Safe to Disable"),
                ("user_service", "User Services"),
                ("system_service", "System Services"),
                ("autostart", "Startup Apps"),
            ):
                self.category_combo.addItem(text, val)
            self.category_combo.currentIndexChanged.connect(self.apply_filters)

            self.sort_combo = QComboBox()
            for val, text in (
                ("rss", "Sort: RAM (High -> Low)"),
                ("cpu", "Sort: CPU (High -> Low)"),
                ("running", "Sort: Running First"),
                ("name", "Sort: Name (A -> Z)"),
            ):
                self.sort_combo.addItem(text, val)
            self.sort_combo.currentIndexChanged.connect(self.apply_filters)

            filters.addWidget(self.search_input, 2)
            filters.addWidget(self.category_combo, 1)
            filters.addWidget(self.sort_combo, 1)
            root.addLayout(filters)

            # Service table
            self.table = QTableWidget(0, 7)
            self.table.setHorizontalHeaderLabels(
                ["Service / Software", "Type", "Safety", "Status", "RAM", "CPU", "Actions"]
            )
            self.table.setSelectionBehavior(QAbstractItemView.SelectionBehavior.SelectRows)
            self.table.setEditTriggers(QAbstractItemView.EditTrigger.NoEditTriggers)
            self.table.verticalHeader().setVisible(False)
            self.table.verticalHeader().setDefaultSectionSize(38)
            hdr = self.table.horizontalHeader()
            hdr.setSectionResizeMode(0, QHeaderView.ResizeMode.Stretch)
            hdr.setSectionResizeMode(1, QHeaderView.ResizeMode.ResizeToContents)
            hdr.setSectionResizeMode(2, QHeaderView.ResizeMode.ResizeToContents)
            hdr.setSectionResizeMode(3, QHeaderView.ResizeMode.ResizeToContents)
            hdr.setSectionResizeMode(4, QHeaderView.ResizeMode.ResizeToContents)
            hdr.setSectionResizeMode(5, QHeaderView.ResizeMode.ResizeToContents)
            hdr.setSectionResizeMode(6, QHeaderView.ResizeMode.Fixed)
            self.table.setColumnWidth(6, 210)
            root.addWidget(self.table, 1)

            self.status_bar = QLabel("Loading services...")
            root.addWidget(self.status_bar)

            # Low-overhead telemetry poll (only while window is open)
            self.telemetry_timer = QTimer(self)
            self.telemetry_timer.setInterval(2500)
            self.telemetry_timer.timeout.connect(self.update_telemetry)
            self.telemetry_timer.start()

            self.update_telemetry()
            self.refresh_all()

        def _run_async(self, fn, callback):
            thread = QThread(self)
            worker = Worker(fn)
            worker.moveToThread(thread)
            thread.started.connect(worker.run)

            def done(result):
                ok, payload = result
                callback(ok, payload)
                thread.quit()

            worker.finished.connect(done)
            thread.finished.connect(worker.deleteLater)
            thread.finished.connect(thread.deleteLater)
            thread.finished.connect(lambda: self._threads.remove(thread) if thread in self._threads else None)
            self._threads.append(thread)
            thread.start()

        def update_telemetry(self):
            t = collect_telemetry()
            ram_ok = t["used_gb"] <= 2.05
            cpu_ok = t["cpu_pct"] <= 2.5
            ram_color = "#2e9f5e" if ram_ok else ("#d9822b" if t["used_gb"] <= 3.5 else "#d64545")
            cpu_color = "#2e9f5e" if cpu_ok else ("#d9822b" if t["cpu_pct"] <= 8.0 else "#d64545")
            self.ram_label.setText(
                f"RAM: <span style='color:{ram_color}'>{t['used_gb']:.2f}</span> / {t['total_gb']:.1f} GB "
                f"(Anon: {t['anon_gb']:.2f} GB, /tmp: {t['tmp_used_gb']*1024:.0f} MB | Goal: 1.5-2.0 GB)"
            )
            self.cpu_label.setText(
                f"CPU: <span style='color:{cpu_color}'>{t['cpu_pct']:.1f}%</span> (Idle Goal: 0-2%)"
            )

        def refresh_all(self):
            self.refresh_btn.setEnabled(False)
            self.status_bar.setText("Refreshing running services and startup applications...")

            def _done(ok, payload):
                self.refresh_btn.setEnabled(True)
                if not ok:
                    self.status_bar.setText(f"Error loading services: {payload}")
                    return
                self._items = payload
                self.apply_filters()
                self.update_telemetry()
                running_cnt = sum(1 for it in self._items if it.is_running)
                enabled_cnt = sum(1 for it in self._items if it.is_enabled)
                self.status_bar.setText(
                    f"Showing {self.table.rowCount()} of {len(self._items)} services/apps "
                    f"({running_cnt} running, {enabled_cnt} enabled at startup)."
                )

            self._run_async(collect_all_services, _done)

        def apply_filters(self):
            query = self.search_input.text().strip().lower()
            cat = self.category_combo.currentData()
            sort_mode = self.sort_combo.currentData()

            filtered = []
            for item in self._items:
                if cat == "running" and not item.is_running:
                    continue
                elif cat == "safe_to_disable" and item.safety != "safe_to_disable":
                    continue
                elif cat in ("user_service", "system_service", "autostart") and item.kind != cat:
                    continue
                if query:
                    hay = f"{item.name} {item.id} {item.description}".lower()
                    if query not in hay:
                        continue
                filtered.append(item)

            if sort_mode == "rss":
                filtered.sort(key=lambda x: (-x.rss_mb, not x.is_running, x.name.lower()))
            elif sort_mode == "cpu":
                filtered.sort(key=lambda x: (-x.cpu_pct, -x.rss_mb, x.name.lower()))
            elif sort_mode == "running":
                filtered.sort(key=lambda x: (not x.is_running, not x.is_enabled, x.name.lower()))
            else:
                filtered.sort(key=lambda x: x.name.lower())

            self.table.setRowCount(len(filtered))
            for row, item in enumerate(filtered):
                title_cell = QTableWidgetItem(f"{item.name}  ({item.id})")
                title_cell.setToolTip(item.description)
                self.table.setItem(row, 0, title_cell)

                self.table.setItem(row, 1, QTableWidgetItem(item.scope_label))

                safety_text = {
                    "essential": "Core Essential",
                    "safe_to_disable": "Safe to Disable",
                    "optional": "Optional",
                }[item.safety]
                safety_cell = QTableWidgetItem(safety_text)
                if item.safety == "essential":
                    safety_cell.setForeground(QColor("#d9822b"))
                elif item.safety == "safe_to_disable":
                    safety_cell.setForeground(QColor("#2e9f5e"))
                self.table.setItem(row, 2, safety_cell)

                status_text = f"{'Running' if item.is_running else 'Stopped'} / {item.enabled_state}"
                status_cell = QTableWidgetItem(status_text)
                if item.is_running:
                    status_cell.setForeground(QColor("#2e9f5e"))
                elif item.enabled_state in {"disabled", "masked"}:
                    status_cell.setForeground(QColor("#888888"))
                self.table.setItem(row, 3, status_cell)

                ram_text = f"{item.rss_mb:.1f} MB" if item.rss_mb > 0 else "—"
                cpu_text = f"{item.cpu_pct:.1f}%" if item.is_running else "—"
                self.table.setItem(row, 4, QTableWidgetItem(ram_text))
                self.table.setItem(row, 5, QTableWidgetItem(cpu_text))

                actions = QWidget()
                al = QHBoxLayout(actions)
                al.setContentsMargins(4, 2, 4, 2)
                al.setSpacing(6)

                is_masked_or_disabled = item.enabled_state in {"disabled", "masked"}
                startup_btn = QPushButton("Enable" if is_masked_or_disabled else "Disable")
                startup_btn.clicked.connect(
                    lambda _, it=item, target_en=is_masked_or_disabled: self.on_toggle_startup(it, target_en)
                )
                al.addWidget(startup_btn)

                if item.is_running or item.kind != "autostart":
                    run_btn = QPushButton("Stop" if item.is_running else "Start")
                    run_btn.clicked.connect(
                        lambda _, it=item, target_start=not item.is_running: self.on_toggle_runtime(it, target_start)
                    )
                    al.addWidget(run_btn)

                self.table.setCellWidget(row, 6, actions)

        def _confirm_if_essential(self, item: ServiceItem, action_desc: str) -> bool:
            if item.safety != "essential":
                return True
            ans = QMessageBox.warning(
                self,
                "Core Essential Service",
                f"'{item.id}' is marked Core Essential for your desktop, network, or audio.\n\n"
                f"Are you sure you want to {action_desc} it?",
                QMessageBox.StandardButton.Yes | QMessageBox.StandardButton.No,
                QMessageBox.StandardButton.No,
            )
            return ans == QMessageBox.StandardButton.Yes

        def on_toggle_startup(self, item: ServiceItem, enable: bool):
            if not enable and not self._confirm_if_essential(item, "disable"):
                return
            self.status_bar.setText(f"{'Enabling' if enable else 'Disabling'} {item.id}...")

            def _done(ok, payload):
                success, msg = payload if ok else (False, payload)
                self.status_bar.setText(msg)
                if not success:
                    QMessageBox.warning(self, "Service Action Failed", msg)
                self.refresh_all()

            self._run_async(lambda: toggle_service_startup(item, enable), _done)

        def on_toggle_runtime(self, item: ServiceItem, start: bool):
            if not start and not self._confirm_if_essential(item, "stop"):
                return
            self.status_bar.setText(f"{'Starting' if start else 'Stopping'} {item.id}...")

            def _done(ok, payload):
                success, msg = payload if ok else (False, payload)
                self.status_bar.setText(msg)
                if not success:
                    QMessageBox.warning(self, "Service Action Failed", msg)
                self.refresh_all()

            self._run_async(lambda: toggle_service_runtime(item, start), _done)

        def on_optimize_idle(self):
            include_root = self.root_cleanup_cb.isChecked()
            self.opt_btn.setEnabled(False)
            self.status_bar.setText("Cleaning stale tmpfs caches and idle daemons...")

            def _done(ok, payload):
                self.opt_btn.setEnabled(True)
                success, msg = payload if ok else (False, payload)
                self.status_bar.setText(msg)
                self.refresh_all()

            self._run_async(lambda: optimize_idle_memory(include_root=include_root), _done)

        def on_disable_safe_bloat(self):
            targets = [
                it
                for it in self._items
                if it.safety == "safe_to_disable"
                and it.kind in ("user_service", "autostart")
                and (it.is_enabled or it.is_running)
            ]
            if not targets:
                QMessageBox.information(
                    self,
                    "Already Clean",
                    "All safe-to-disable user services and startup apps are already stopped/disabled.",
                )
                return

            names = "\n".join(f"• {it.name} ({it.id})" for it in targets[:20])
            ans = QMessageBox.question(
                self,
                "Disable Safe Idle Services",
                f"Disable & stop these {len(targets)} non-essential user/startup services?\n\n{names}",
                QMessageBox.StandardButton.Yes | QMessageBox.StandardButton.No,
                QMessageBox.StandardButton.No,
            )
            if ans != QMessageBox.StandardButton.Yes:
                return

            def _batch():
                results = []
                for it in targets:
                    ok, msg = toggle_service_startup(it, False)
                    results.append((ok, msg))
                return True, f"Disabled {sum(1 for ok, _ in results if ok)}/{len(results)} idle services."

            self.status_bar.setText("Disabling safe non-essential user services...")
            self._run_async(_batch, lambda ok, payload: (self.status_bar.setText(payload[1] if ok else str(payload)), self.refresh_all()))

    app = QApplication(sys.argv)
    app.setApplicationName("Liquid KDE Service & Startup Manager")
    win = ServiceManagerWindow()
    win.show()
    return app.exec()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Liquid KDE Service & Startup Manager")
    parser.add_argument("--list", action="store_true", help="Print discovered services and exit")
    parser.add_argument("--json", action="store_true", help="Output services & telemetry as JSON")
    parser.add_argument("--optimize-idle", action="store_true", help="Clean idle temp/user daemons now")
    args = parser.parse_args(argv)

    if args.optimize_idle:
        _, msg = optimize_idle_memory(include_root=False)
        print(msg)
        return 0

    if args.list or args.json:
        psutil.cpu_percent(interval=None)
        items = collect_all_services()
        telemetry = collect_telemetry()
        if args.json:
            print(
                json.dumps(
                    {
                        "telemetry": telemetry,
                        "services": [
                            {
                                "id": it.id,
                                "name": it.name,
                                "kind": it.kind,
                                "enabled_state": it.enabled_state,
                                "is_enabled": it.is_enabled,
                                "is_running": it.is_running,
                                "safety": it.safety,
                                "rss_mb": round(it.rss_mb, 2),
                                "cpu_pct": round(it.cpu_pct, 2),
                            }
                            for it in items
                        ],
                    },
                    indent=2,
                )
            )
            return 0
        print(
            f"RAM Used: {telemetry['used_gb']:.2f}/{telemetry['total_gb']:.1f} GB "
            f"(Anon {telemetry['anon_gb']:.2f} GB, /tmp {telemetry['tmp_used_gb']*1024:.0f} MB) | "
            f"CPU: {telemetry['cpu_pct']:.1f}%"
        )
        for it in sorted(items, key=lambda x: (-x.rss_mb, not x.is_running, x.name.lower())):
            if it.is_running or it.is_enabled:
                print(
                    f"[{it.scope_label:14s}] {it.id:42s} | "
                    f"{'RUN' if it.is_running else 'OFF'} | {it.enabled_state:9s} | "
                    f"{it.rss_mb:6.1f} MB | {it.safety}"
                )
        return 0

    return launch_gui()


if __name__ == "__main__":
    sys.exit(main())
