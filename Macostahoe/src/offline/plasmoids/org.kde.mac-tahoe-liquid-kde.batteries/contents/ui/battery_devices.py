#!/usr/bin/env python3
# COPYRIGHT AND PROVENANCE NOTICE
# Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
# Modified by: Aayan Singh (2026-12-21)
# STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
# A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.
#
# SPDX-License-Identifier: GPL-3.0-or-later
"""Collect live battery status from laptop sysfs, ADB phones, KDE Connect, and UPower peripherals."""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
from pathlib import Path
from typing import Any


def _read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8", errors="ignore").strip()
    except OSError:
        return ""


def _read_int(path: Path) -> int | None:
    raw = _read_text(path)
    try:
        return int(raw)
    except ValueError:
        return None


def _is_low_power_mode() -> bool:
    if not shutil.which("powerprofilesctl"):
        return False
    try:
        res = subprocess.run(["powerprofilesctl", "get"], capture_output=True, text=True, timeout=1.0)
        return res.returncode == 0 and res.stdout.strip() == "power-saver"
    except Exception:
        return False


def _classify_kind(text: str, default: str = "headphones") -> str:
    t = text.lower()
    if any(k in t for k in ("phone", "iphone", "pixel", "galaxy", "oneplus", "redmi", "xiaomi", "android", "oppo", "vivo", "realme", "nothing", "motorola")):
        return "phone"
    if any(k in t for k in ("tablet", "ipad", "tab ")):
        return "tablet"
    if any(k in t for k in ("watch", "band", "fitbit", "garmin")):
        return "watch"
    if "case" in t and any(k in t for k in ("buds", "airpod", "earpod", "airdope", "tws", "earbud", "charging")):
        return "case"
    if any(k in t for k in ("buds", "airpod", "earpod", "airdope", "tws", "earbud")):
        return "earbuds"
    if any(k in t for k in ("speaker", "boom", "soundbar")):
        return "speaker"
    if any(k in t for k in ("headphone", "headset", "wh-1000", "xm4", "xm5", "bose", "jbl", "beats", "sony", "audio")):
        return "headphones"
    if any(k in t for k in ("mouse", "trackpad", "magic mouse", "mx master")):
        return "mouse"
    if any(k in t for k in ("keyboard", "keychron")):
        return "keyboard"
    if any(k in t for k in ("gamepad", "controller", "dualsense", "dualshock", "xbox", "joystick")):
        return "gamepad"
    if any(k in t for k in ("laptop", "notebook", "macbook", "thinkpad", "bat")):
        return "laptop"
    return default


def _collect_laptop(low_power: bool) -> list[dict[str, Any]]:
    base = Path("/sys/class/power_supply")
    if not base.is_dir():
        return []
    ac_online = False
    devices: list[dict[str, Any]] = []
    for entry in sorted(base.iterdir()):
        kind = _read_text(entry / "type")
        if kind == "Mains" and _read_int(entry / "online") == 1:
            ac_online = True
    for entry in sorted(base.iterdir()):
        if _read_text(entry / "type") != "Battery":
            continue
        scope = _read_text(entry / "scope").lower()
        if scope == "device":
            continue  # peripheral battery handled via UPower below
        cap = _read_int(entry / "capacity")
        if cap is None:
            continue
        status = _read_text(entry / "status")
        charging = (status == "Charging")
        plugged = ac_online or charging
        # Try clean hostname or fallback "Laptop"
        name = "Laptop"
        devices.append({
            "id": f"sysfs:{entry.name}",
            "name": name,
            "kind": "laptop",
            "percent": max(0, min(100, cap)),
            "charging": charging,
            "plugged": plugged,
            "lowPower": low_power,
            "source": "system",
        })
    return devices


def _collect_adb() -> list[dict[str, Any]]:
    if not shutil.which("adb"):
        return []
    devices: list[dict[str, Any]] = []
    try:
        res = subprocess.run(["adb", "devices", "-l"], capture_output=True, text=True, timeout=2.0)
        if res.returncode != 0:
            return []
        for line in res.stdout.splitlines()[1:]:
            line = line.strip()
            if not line:
                continue
            parts = line.split()
            if len(parts) < 2 or parts[1] != "device":
                continue
            serial = parts[0]
            model = ""
            for tok in parts[2:]:
                if tok.startswith("model:"):
                    model = tok[6:].replace("_", " ").strip()
                    break
            # Query battery via dumpsys
            b_res = subprocess.run(
                ["adb", "-s", serial, "shell", "dumpsys", "battery"],
                capture_output=True, text=True, timeout=2.0,
            )
            if b_res.returncode != 0:
                continue
            level = None
            scale = 100
            status_code = 0
            powered = False
            for bl in b_res.stdout.splitlines():
                bl = bl.strip()
                if bl.startswith("level:"):
                    try:
                        level = int(bl.split(":", 1)[1].strip())
                    except ValueError:
                        pass
                elif bl.startswith("scale:"):
                    try:
                        scale = max(1, int(bl.split(":", 1)[1].strip()))
                    except ValueError:
                        pass
                elif bl.startswith("status:"):
                    try:
                        status_code = int(bl.split(":", 1)[1].strip())
                    except ValueError:
                        pass
                elif bl.startswith(("AC powered:", "USB powered:", "Wireless powered:")):
                    if "true" in bl.lower():
                        powered = True
            if level is None:
                continue
            pct = max(0, min(100, round(level * 100 / scale)))
            if not model:
                m_res = subprocess.run(
                    ["adb", "-s", serial, "shell", "getprop", "ro.product.marketname"],
                    capture_output=True, text=True, timeout=1.0,
                )
                model = m_res.stdout.strip()
                if not model:
                    m_res = subprocess.run(
                        ["adb", "-s", serial, "shell", "getprop", "ro.product.model"],
                        capture_output=True, text=True, timeout=1.0,
                    )
                    model = m_res.stdout.strip() or "Android Phone"
            devices.append({
                "id": f"adb:{serial}",
                "name": model,
                "kind": _classify_kind(model, "phone"),
                "percent": pct,
                "charging": status_code == 2,
                "plugged": powered or status_code in (2, 5),
                "lowPower": False,
                "source": "adb",
            })
    except Exception:
        return []
    return devices


def _collect_kdeconnect() -> list[dict[str, Any]]:
    if not shutil.which("qdbus6"):
        return []
    # Only query if kdeconnect is already running on D-Bus (never trigger masked unit errors).
    try:
        chk = subprocess.run(
            ["qdbus6", "org.freedesktop.DBus", "/org/freedesktop/DBus",
             "org.freedesktop.DBus.NameHasOwner", "org.kde.kdeconnect"],
            capture_output=True, text=True, timeout=0.8,
        )
        if chk.returncode != 0 or chk.stdout.strip().lower() != "true":
            return []
        res = subprocess.run(
            ["qdbus6", "org.kde.kdeconnect", "/modules/kdeconnect",
             "org.kde.kdeconnect.daemon.devices", "true", "true"],
            capture_output=True, text=True, timeout=1.0,
        )
        if res.returncode != 0:
            return []
        devices: list[dict[str, Any]] = []
        for dev_id in [x.strip() for x in res.stdout.splitlines() if x.strip()]:
            base_path = f"/modules/kdeconnect/devices/{dev_id}"
            charge_res = subprocess.run(
                ["qdbus6", "org.kde.kdeconnect", f"{base_path}/battery",
                 "org.kde.kdeconnect.device.battery.charge"],
                capture_output=True, text=True, timeout=0.8,
            )
            if charge_res.returncode != 0:
                continue
            try:
                pct = int(charge_res.stdout.strip())
            except ValueError:
                continue
            if pct < 0:
                continue
            chg_res = subprocess.run(
                ["qdbus6", "org.kde.kdeconnect", f"{base_path}/battery",
                 "org.kde.kdeconnect.device.battery.isCharging"],
                capture_output=True, text=True, timeout=0.8,
            )
            charging = chg_res.returncode == 0 and chg_res.stdout.strip().lower() == "true"
            name_res = subprocess.run(
                ["qdbus6", "org.kde.kdeconnect", base_path, "org.kde.kdeconnect.device.name"],
                capture_output=True, text=True, timeout=0.8,
            )
            name = name_res.stdout.strip() or "Phone"
            type_res = subprocess.run(
                ["qdbus6", "org.kde.kdeconnect", base_path, "org.kde.kdeconnect.device.type"],
                capture_output=True, text=True, timeout=0.8,
            )
            dev_type = type_res.stdout.strip().lower()
            kind = "tablet" if "tablet" in dev_type else _classify_kind(name, "phone")
            devices.append({
                "id": f"kdeconnect:{dev_id}",
                "name": name,
                "kind": kind,
                "percent": max(0, min(100, pct)),
                "charging": charging,
                "plugged": charging,
                "lowPower": False,
                "source": "kdeconnect",
            })
        return devices
    except Exception:
        return []


def _collect_upower_peripherals() -> list[dict[str, Any]]:
    if not shutil.which("upower"):
        return []
    devices: list[dict[str, Any]] = []
    try:
        res = subprocess.run(["upower", "-d"], capture_output=True, text=True, timeout=2.0)
        if res.returncode != 0:
            return []
        blocks = re.split(r"(?=^Device:\s+)", res.stdout, flags=re.MULTILINE)
        for blk in blocks:
            blk = blk.strip()
            if not blk.startswith("Device:"):
                continue
            path_line = blk.splitlines()[0].split(":", 1)[1].strip()
            if "DisplayDevice" in path_line or "line_power_" in path_line:
                continue
            power_supply = re.search(r"^\s*power supply:\s*(\w+)", blk, re.MULTILINE)
            if power_supply and power_supply.group(1).lower() == "yes":
                continue  # Internal laptop battery already added via sysfs
            pct_m = re.search(r"^\s*percentage:\s*(\d+)%", blk, re.MULTILINE)
            if not pct_m:
                continue
            pct = max(0, min(100, int(pct_m.group(1))))
            model_m = re.search(r"^\s*model:\s*(.+)$", blk, re.MULTILINE)
            vendor_m = re.search(r"^\s*vendor:\s*(.+)$", blk, re.MULTILINE)
            state_m = re.search(r"^\s*state:\s*(.+)$", blk, re.MULTILINE)
            type_hint = path_line.split("/")[-1]
            model = model_m.group(1).strip() if model_m else ""
            vendor = vendor_m.group(1).strip() if vendor_m else ""
            name = model or vendor or type_hint.replace("_", " ").title()
            state = state_m.group(1).strip().lower() if state_m else ""
            charging = (state == "charging")
            kind = _classify_kind(f"{type_hint} {name}", "headphones")
            devices.append({
                "id": f"upower:{path_line}",
                "name": name,
                "kind": kind,
                "percent": pct,
                "charging": charging,
                "plugged": charging or state == "fully-charged",
                "lowPower": False,
                "source": "bluetooth",
            })
    except Exception:
        return []
    return devices


def main() -> int:
    low_power = _is_low_power_mode()
    devices: list[dict[str, Any]] = []
    devices.extend(_collect_laptop(low_power))

    # Deduplicate phones that appear in both ADB and KDE Connect by normalized name
    adb_devs = _collect_adb()
    devices.extend(adb_devs)
    seen_names = {d["name"].lower().strip() for d in adb_devs}

    for dev in _collect_kdeconnect():
        if dev["name"].lower().strip() not in seen_names:
            devices.append(dev)
            seen_names.add(dev["name"].lower().strip())

    devices.extend(_collect_upower_peripherals())
    print(json.dumps(devices))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
