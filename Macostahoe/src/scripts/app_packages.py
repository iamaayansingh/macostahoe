"""Package download and system installation helpers for optional desktop utilities."""

from __future__ import annotations

import json
import os
import platform
import shutil
import subprocess
import tempfile
import urllib.error
import urllib.request
from pathlib import Path

from distro import is_debian_family, local_package_install_commands
from localization import tr
from steps._helpers import have, ok, warn
from utils import pkg_sync_install, run_user


def download_localsend_deb(dest_dir: Path) -> Path | None:
    """Fetch the latest official LocalSend .deb matching the host architecture."""
    machine = platform.machine().lower()
    if machine in ("x86_64", "amd64"):
        arch_tag = "linux-x86-64.deb"
    elif machine in ("aarch64", "arm64"):
        arch_tag = "linux-arm-64.deb"
    else:
        return None
    api_url = "https://api.github.com/repos/localsend/localsend/releases/latest"
    req = urllib.request.Request(api_url, headers={"User-Agent": "macos-tahoe-liquid-kde-installer"})
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            release = json.loads(resp.read().decode("utf-8"))
    except (OSError, ValueError, urllib.error.URLError) as exc:
        warn(tr("Could not query LocalSend releases: {exc}", exc=exc))
        return None
    assets = release.get("assets") if isinstance(release, dict) else None
    if not isinstance(assets, list):
        return None
    download_url = ""
    asset_name = ""
    for asset in assets:
        if not isinstance(asset, dict):
            continue
        name = str(asset.get("name") or "")
        url = str(asset.get("browser_download_url") or "")
        if name.endswith(arch_tag) and url.startswith("https://"):
            download_url = url
            asset_name = Path(name).name
            break
    if not download_url:
        return None
    dest = dest_dir / asset_name
    dl_req = urllib.request.Request(download_url, headers={"User-Agent": "macos-tahoe-liquid-kde-installer"})
    try:
        with urllib.request.urlopen(dl_req, timeout=120) as resp, dest.open("wb") as out:
            shutil.copyfileobj(resp, out)
        return dest if dest.is_file() and dest.stat().st_size > 0 else None
    except (OSError, urllib.error.URLError) as exc:
        warn(tr("Could not download LocalSend package: {exc}", exc=exc))
        dest.unlink(missing_ok=True)
        return None


def _run_priv(cmd: list[str], timeout: int = 180) -> subprocess.CompletedProcess | None:
    if os.geteuid() == 0:
        argv = cmd
    elif os.getuid() == 0:
        def _elevate():
            os.setgid(0)
            os.setuid(0)
        try:
            return subprocess.run(
                cmd, check=False, capture_output=True, text=True,
                timeout=timeout, preexec_fn=_elevate,
            )
        except (OSError, subprocess.TimeoutExpired):
            return None
    else:
        argv = ["sudo", "-n", *cmd] if have("sudo") else cmd
    try:
        return subprocess.run(argv, check=False, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return None


def ensure_localsend_installed(is_installed_fn) -> None:
    """Install LocalSend via native packages, official .deb release, or Flatpak."""
    if is_installed_fn():
        ok(tr("LocalSend already installed"))
        return
    for pkg in ("localsend", "localsend-bin"):
        if pkg_sync_install(pkg) and is_installed_fn():
            ok(tr("Installed LocalSend ({pkg})", pkg=pkg))
            return
    if is_debian_family():
        with tempfile.TemporaryDirectory(prefix="mttkde-localsend-") as tmp:
            deb = download_localsend_deb(Path(tmp))
            if deb is not None:
                cmds = local_package_install_commands(str(deb))
                res = _run_priv(cmds[0], timeout=180)
                if res is not None and res.returncode == 0 and is_installed_fn():
                    ok(tr("Installed LocalSend from official GitHub release"))
                    return
                for cmd in cmds[1:]:
                    _run_priv(cmd, timeout=120)
                if is_installed_fn():
                    ok(tr("Installed LocalSend from official GitHub release"))
                    return
    if have("flatpak"):
        run_user(
            ["flatpak", "remote-add", "--if-not-exists", "flathub", "https://flathub.org/repo/flathub.flatpakrepo"],
            check=False, capture_output=True, timeout=60,
        )
        res = run_user(
            ["flatpak", "install", "-y", "--noninteractive", "flathub", "org.localsend.localsend_app"],
            check=False, capture_output=True, text=True, timeout=300,
        )
        if res.returncode == 0 and is_installed_fn():
            ok(tr("Installed LocalSend via Flatpak"))
            return
    warn(tr("LocalSend could not be installed automatically — install it manually from https://localsend.org"))
