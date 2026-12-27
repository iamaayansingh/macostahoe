#!/usr/bin/env python3
# COPYRIGHT AND PROVENANCE NOTICE
# Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
# Modified by: Aayan Singh (2026-12-21)
# STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
# A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.
#
# SPDX-License-Identifier: GPL-3.0-or-later
"""Detect background-running GUI apps for the Dock and cleanly quit them."""

from __future__ import annotations

import json
import os
import shlex
import signal
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

# Core session / tray infrastructure processes that should never appear as Dock apps or be killed.
SKIP_EXEC_BASENAMES = {
    "plasmashell", "kwin_wayland", "kwin_x11", "kwin_wayland_wrapper", "ksmserver",
    "kded6", "kded5", "krunner", "kaccess", "kglobalacceld", "kactivitymanagerd",
    "kscreen_backend_launcher", "org_kde_powerdevil", "xdg-desktop-portal",
    "xdg-desktop-portal-kde", "xdg-desktop-portal-gtk", "dbus-daemon", "dbus-broker",
    "systemd", "xwayland", "wayland-proxy", "pipewire", "wireplumber", "pulseaudio",
    "gnome-keyring-daemon", "polkit-kde-authentication-agent-1", "baloo_file",
    "kalarm", "klipper", "kwalletd6", "kwalletd5", "ssh-agent", "gpg-agent",
    "nm-applet", "blueman-applet", "blueman-tray", "kdeconnectd", "ksystemstats",
    "mactahoe-airdrop", "airplay-vnc", "uxplay-tray", "vnc-tray", "uxplay",
    "mac-tahoe-clipd", "mac-tahoe-clipboard", "mac-tahoe-glass-surfaces",
    "bash", "sh", "zsh", "dash", "fish", "env", "python", "python3", "perl", "node",
    "chrome_crashpad_handler", "crashpad_handler", "cat", "sleep", "tee",
    "startplasma-wayland", "startplasma-x11", "dbus-run-session",
}

HELPER_ARG_MARKERS = (
    "--type=zygote", "--type=renderer", "--type=gpu-process", "--type=utility",
    "--type=broker", "--type=crashpad-handler", "--type=ppapi",
    "crashpad", "sandbox-helper",
)

# Extra executable aliases where desktop Exec= wrapper differs from actual runtime binary name.
EXEC_ALIASES: dict[str, set[str]] = {
    "brave-browser-stable": {"brave", "brave-browser"},
    "brave-browser": {"brave", "brave-browser-stable"},
    "google-chrome-stable": {"chrome", "google-chrome"},
    "google-chrome": {"chrome", "google-chrome-stable"},
    "chromium-browser": {"chromium", "chromium-browser"},
    "firefox-esr": {"firefox-esr", "firefox"},
    "firefox": {"firefox", "firefox-esr"},
    "telegram-desktop": {"telegram-desktop", "Telegram"},
    "code": {"code", "code-oss"},
    "com.blackmagicdesign.resolve": {"resolve"},
    "gnome-system-monitor-kde": {"gnome-system-monitor", "plasma-systemmonitor"},
    "org.kde.gwenview": {"gwenview"},
}


def _desktop_dirs() -> list[Path]:
    home = Path.home()
    dirs = [
        home / ".local/share/applications",
        Path("/usr/local/share/applications"),
        Path("/usr/share/applications"),
        home / ".local/share/flatpak/exports/share/applications",
        Path("/var/lib/flatpak/exports/share/applications"),
    ]
    return [d for d in dirs if d.is_dir()]


def _parse_desktop(path: Path) -> dict[str, str]:
    data: dict[str, str] = {"id": path.name, "path": str(path)}
    in_entry = False
    try:
        for raw in path.read_text(encoding="utf-8", errors="ignore").splitlines():
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("["):
                in_entry = (line == "[Desktop Entry]")
                continue
            if not in_entry or "=" not in line:
                continue
            k, v = line.split("=", 1)
            k = k.strip()
            if k in ("Name", "Exec", "Icon", "StartupWMClass", "NoDisplay", "Type", "Terminal", "Hidden"):
                data[k] = v.strip()
    except OSError:
        pass
    return data


def _extract_exec_tokens(exec_line: str) -> list[str]:
    if not exec_line:
        return []
    try:
        parts = shlex.split(exec_line)
    except ValueError:
        parts = exec_line.split()
    tokens: list[str] = []
    i = 0
    while i < len(parts):
        p = parts[i]
        if p == "env" or ("=" in p and not p.startswith("/") and not tokens):
            i += 1
            continue
        if p.startswith("%"):
            i += 1
            continue
        base = os.path.basename(p)
        if base in ("flatpak", "snap", "sh", "bash", "python3", "python"):
            if base == "flatpak" and "run" in parts[i:]:
                # Grab the flatpak app id (last non-flag arg after 'run')
                for arg in reversed(parts[i + 1:]):
                    if not arg.startswith("-") and not arg.startswith("%") and "." in arg:
                        tokens.append(arg.lower())
                        break
                break
            i += 1
            continue
        tokens.append(base)
        tokens.extend(EXEC_ALIASES.get(base, ()))
        break
    return [t for t in tokens if t and t.lower() not in SKIP_EXEC_BASENAMES]


def _default_browser_id() -> str:
    try:
        res = subprocess.run(["xdg-settings", "get", "default-web-browser"],
                             capture_output=True, text=True, timeout=1.0)
        val = res.stdout.strip()
        if val.endswith(".desktop"):
            return val
    except Exception:
        pass
    return ""


def _default_filemanager_id() -> str:
    try:
        res = subprocess.run(["xdg-mime", "query", "default", "inode/directory"],
                             capture_output=True, text=True, timeout=1.0)
        val = res.stdout.strip()
        if val.endswith(".desktop"):
            return val
    except Exception:
        pass
    return ""


def _resolve_launcher_id(raw: str, browser_id: str, fm_id: str) -> str:
    s = raw.strip()
    if not s:
        return ""
    if s.startswith("preferred://browser"):
        return browser_id
    if s.startswith("preferred://filemanager"):
        return fm_id
    for prefix in ("applications:", "file://"):
        if s.startswith(prefix):
            s = s[len(prefix):]
    if "?" in s:
        s = s.split("?", 1)[0]
    base = os.path.basename(s)
    if base.endswith(".desktop"):
        return base
    return base + ".desktop"


def _load_desktop_catalog() -> dict[str, dict[str, Any]]:
    catalog: dict[str, dict[str, Any]] = {}
    for d in reversed(_desktop_dirs()):
        try:
            entries = list(d.glob("*.desktop"))
        except OSError:
            continue
        for p in entries:
            meta = _parse_desktop(p)
            if meta.get("Type") != "Application":
                continue
            exec_tokens = _extract_exec_tokens(meta.get("Exec", ""))
            wm_class = meta.get("StartupWMClass", "").strip()
            catalog[p.name] = {
                "id": p.name,
                "name": meta.get("Name", p.stem),
                "icon": meta.get("Icon", ""),
                "noDisplay": meta.get("NoDisplay", "").lower() == "true" or meta.get("Hidden", "").lower() == "true",
                "execTokens": exec_tokens,
                "execLower": {t.lower() for t in exec_tokens},
                "wmClassLower": wm_class.lower() if wm_class else "",
                "stemLower": p.stem.lower(),
            }
    return catalog


def _scan_processes() -> list[dict[str, Any]]:
    my_uid = os.getuid()
    my_pid = os.getpid()
    procs: list[dict[str, Any]] = []
    proc_root = Path("/proc")
    for entry in proc_root.iterdir():
        name = entry.name
        if not name.isdigit():
            continue
        pid = int(name)
        if pid <= 1 or pid == my_pid:
            continue
        try:
            st = entry.stat()
            if st.st_uid != my_uid:
                continue
            raw_cmd = (entry / "cmdline").read_bytes()
            if not raw_cmd:
                continue
            parts = [p.decode("utf-8", errors="ignore") for p in raw_cmd.split(b"\0") if p]
            if not parts:
                continue
            joined_lower = " ".join(parts).lower()
            if any(marker in joined_lower for marker in HELPER_ARG_MARKERS):
                continue
            argv0_base = os.path.basename(parts[0])
            exe_base = ""
            try:
                exe_base = os.path.basename(os.readlink(entry / "exe")).replace(" (deleted)", "")
            except OSError:
                pass
            comm = ""
            try:
                comm = (entry / "comm").read_text(encoding="utf-8", errors="ignore").strip()
            except OSError:
                pass
            # Skip non-GUI infrastructure & pure shells running unrelated scripts.
            cand_lower = {x.lower() for x in (argv0_base, exe_base, comm) if x}
            if cand_lower and cand_lower.issubset(SKIP_EXEC_BASENAMES):
                continue
            procs.append({
                "pid": pid,
                "argv0": argv0_base,
                "exe": exe_base,
                "comm": comm,
                "parts": parts,
                "joinedLower": joined_lower,
                "tokensLower": {x.lower() for x in (argv0_base, exe_base) if x and x.lower() not in SKIP_EXEC_BASENAMES},
            })
        except OSError:
            continue
    return procs


def _tray_pids() -> set[int]:
    pids: set[int] = set()
    try:
        res = subprocess.run(
            ["qdbus6", "org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher",
             "org.kde.StatusNotifierWatcher.RegisteredStatusNotifierItems"],
            capture_output=True, text=True, timeout=1.0,
        )
        if res.returncode != 0:
            return pids
        for raw in res.stdout.splitlines():
            item = raw.strip()
            if not item:
                continue
            # Formats: "org.kde.StatusNotifierItem-22505-1/StatusNotifierItem" or ":1.2621/StatusNotifierItem"
            service = item.split("/", 1)[0]
            if service.startswith(":"):
                p_res = subprocess.run(
                    ["qdbus6", "org.freedesktop.DBus", "/org/freedesktop/DBus",
                     "org.freedesktop.DBus.GetConnectionUnixProcessID", service],
                    capture_output=True, text=True, timeout=0.6,
                )
                if p_res.returncode == 0 and p_res.stdout.strip().isdigit():
                    pids.add(int(p_res.stdout.strip()))
            elif "-" in service:
                parts = service.split("-")
                for tok in parts[1:]:
                    if tok.isdigit():
                        pids.add(int(tok))
                        break
    except Exception:
        pass
    return pids


def _match_desktop_to_pids(entry: dict[str, Any], procs: list[dict[str, Any]]) -> list[int]:
    matched: list[int] = []
    targets = set(entry["execLower"])
    if entry["wmClassLower"] and entry["wmClassLower"] not in SKIP_EXEC_BASENAMES:
        targets.add(entry["wmClassLower"])
    # Also match exact desktop stem if it's specific (avoid generic 1-word names like 'app' or 'settings')
    stem = entry["stemLower"]
    if stem and len(stem) >= 4 and "." not in stem and stem not in SKIP_EXEC_BASENAMES:
        targets.add(stem)
    if not targets:
        return matched
    for pr in procs:
        if pr["tokensLower"] & targets:
            matched.append(pr["pid"])
            continue
        # Match interpreted app wrapper like "python3 /path/to/app" or "electron /opt/app"
        for p in pr["parts"][1:3]:
            if "/" in p and os.path.basename(p).lower() in targets:
                matched.append(pr["pid"])
                break
    return sorted(set(matched))


def cmd_status(raw_launchers: list[str], open_window_ids: list[str]) -> int:
    catalog = _load_desktop_catalog()
    procs = _scan_processes()
    browser_id = _default_browser_id()
    fm_id = _default_filemanager_id()

    pinned_map: dict[str, str] = {}  # desktop_id -> original launcher url
    for raw in raw_launchers:
        did = _resolve_launcher_id(raw, browser_id, fm_id)
        if not did or did in ("org.kde.mac-tahoe-liquid-kde.apps.desktop",
                              "org.kde.mac-tahoe-liquid-kde.settings.desktop"):
            continue
        pinned_map[did] = raw

    open_set = {x.lower().replace(".desktop", "") for x in open_window_ids if x}
    running_ids: list[str] = []
    pids_map: dict[str, list[int]] = {}
    matched_pids: set[int] = set()

    for did, raw_url in pinned_map.items():
        entry = catalog.get(did)
        if not entry:
            # Synthesize simple lookup for desktop ID stem
            stem = did[:-8] if did.endswith(".desktop") else did
            aliases = EXEC_ALIASES.get(stem, set())
            entry = {
                "id": did,
                "execLower": {stem.lower()} | {a.lower() for a in aliases},
                "wmClassLower": stem.lower(),
                "stemLower": stem.lower(),
            }
        # Skip matching dolphin/nautilus if only background portal helper exists
        pids = _match_desktop_to_pids(entry, procs)
        if pids:
            running_ids.append(did)
            pids_map[did] = pids
            pids_map[raw_url] = pids
            stem_key = did[:-8] if did.endswith(".desktop") else did
            pids_map[stem_key] = pids
            matched_pids.update(pids)

    # Detect unpinned GUI apps sitting in the system tray (e.g. Telegram/Discord/LocalSend/Spotify if unpinned).
    unpinned: list[dict[str, Any]] = []
    seen_unpinned: set[str] = set()
    tray = _tray_pids()
    if tray:
        tray_procs = [p for p in procs if p["pid"] in tray and p["pid"] not in matched_pids]
        for did, entry in catalog.items():
            if did in pinned_map or entry["noDisplay"] or did in seen_unpinned:
                continue
            if did.startswith(("org.kde.plasma.", "org.kde.mac-tahoe-liquid-kde.", "org.kde.mac.tahoe.")):
                continue
            # Skip desktop apps that already have an open window in the task manager
            if entry["stemLower"] in open_set or did.lower() in open_set:
                continue
            pids = _match_desktop_to_pids(entry, tray_procs)
            if pids:
                seen_unpinned.add(did)
                unpinned.append({
                    "id": did,
                    "name": entry["name"],
                    "icon": entry["icon"] or entry["stemLower"],
                    "launcherUrl": f"applications:{did}",
                    "pids": pids,
                })

    print(json.dumps({
        "running": sorted(set(running_ids)),
        "pids": pids_map,
        "unpinned": unpinned[:6],
    }))
    return 0


def _pid_is_safe(pid: int) -> bool:
    if pid <= 1 or pid == os.getpid():
        return False
    entry = Path(f"/proc/{pid}")
    try:
        if entry.stat().st_uid != os.getuid():
            return False
        comm = (entry / "comm").read_text(encoding="utf-8", errors="ignore").strip().lower()
        exe = os.path.basename(os.readlink(entry / "exe")).replace(" (deleted)", "").lower()
        if comm in SKIP_EXEC_BASENAMES and exe in SKIP_EXEC_BASENAMES:
            return False
        if exe in ("plasmashell", "kwin_wayland", "kwin_x11", "systemd", "dbus-daemon", "xwayland"):
            return False
    except OSError:
        return False
    return True


def cmd_quit(launcher: str, app_id: str, seed_pid: int) -> int:
    catalog = _load_desktop_catalog()
    procs = _scan_processes()
    browser_id = _default_browser_id()
    fm_id = _default_filemanager_id()

    targets: set[int] = set()
    did = _resolve_launcher_id(launcher, browser_id, fm_id) if launcher else ""
    if not did and app_id:
        did = _resolve_launcher_id(app_id, browser_id, fm_id)

    entry = catalog.get(did) if did else None
    if entry:
        targets.update(_match_desktop_to_pids(entry, procs))

    # Also include seed_pid and any sibling process sharing its exact executable (handles wrapper/browser trees).
    if seed_pid > 1 and _pid_is_safe(seed_pid):
        targets.add(seed_pid)
        try:
            seed_exe = os.path.basename(os.readlink(f"/proc/{seed_pid}/exe")).replace(" (deleted)", "").lower()
            if seed_exe and seed_exe not in SKIP_EXEC_BASENAMES:
                for pr in procs:
                    if pr["exe"].lower() == seed_exe:
                        targets.add(pr["pid"])
        except OSError:
            pass

    # If the desktop entry is Telegram, also run native -quit cleanly before SIGTERM? SIGTERM works cleanly too!
    safe_targets = sorted(p for p in targets if _pid_is_safe(p))
    if not safe_targets:
        return 0

    for pid in safe_targets:
        try:
            os.kill(pid, signal.SIGTERM)
        except OSError:
            pass

    # Give apps up to 1.8s to save state and exit cleanly before SIGKILL.
    deadline = time.monotonic() + 1.8
    alive = set(safe_targets)
    while alive and time.monotonic() < deadline:
        time.sleep(0.15)
        alive = {p for p in alive if Path(f"/proc/{p}").exists()}

    for pid in sorted(alive):
        try:
            os.kill(pid, signal.SIGKILL)
        except OSError:
            pass
    return 0


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        return 1
    cmd = argv[1]
    if cmd == "status":
        launchers: list[str] = []
        open_ids: list[str] = []
        mode = "launchers"
        for a in argv[2:]:
            if a == "--open":
                mode = "open"
                continue
            if mode == "open":
                open_ids.append(a)
            else:
                launchers.append(a)
        return cmd_status(launchers, open_ids)
    if cmd == "quit":
        launcher = ""
        app_id = ""
        seed_pid = 0
        i = 2
        while i < len(argv):
            if argv[i] == "--launcher" and i + 1 < len(argv):
                launcher = argv[i + 1]
                i += 2
            elif argv[i] == "--appid" and i + 1 < len(argv):
                app_id = argv[i + 1]
                i += 2
            elif argv[i] == "--pid" and i + 1 < len(argv):
                try:
                    seed_pid = int(argv[i + 1])
                except ValueError:
                    seed_pid = 0
                i += 2
            else:
                i += 1
        return cmd_quit(launcher, app_id, seed_pid)
    return 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
