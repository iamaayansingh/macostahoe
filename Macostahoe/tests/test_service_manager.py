"""Tests for service_manager.py backend parsing, toggling, and cleanup."""

from pathlib import Path
from types import SimpleNamespace
import sys

SCRIPTS_DIR = Path(__file__).resolve().parents[1] / "src/scripts"
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

import service_manager as sm  # noqa: E402


def test_parse_systemd_units_merges_unit_files_and_transient_runtime():
    unit_files = """
    obex.service enabled enabled
    kde-baloo.service masked disabled
    networkmanager.service enabled enabled
    """
    units = """
    obex.service loaded active running Bluetooth OBEX service
    mttkde-local-model.service loaded active running [systemd-run] /usr/local/bin/ollama serve
    networkmanager.service loaded active running Network Manager
    """
    items = sm.parse_systemd_units(
        unit_files,
        units,
        kind="user_service",
        proc_by_unit={"obex.service": {"pids": [101], "rss_mb": 12.5, "cpu_pct": 0.2}},
    )
    by_id = {item.id: item for item in items}
    assert by_id["obex.service"].is_running is True
    assert by_id["obex.service"].is_enabled is True
    assert by_id["obex.service"].rss_mb == 12.5
    assert by_id["obex.service"].safety == "safe_to_disable"

    assert by_id["kde-baloo.service"].enabled_state == "masked"
    assert by_id["kde-baloo.service"].is_enabled is False

    assert by_id["mttkde-local-model.service"].enabled_state == "transient"
    assert by_id["mttkde-local-model.service"].is_running is True
    assert by_id["mttkde-local-model.service"].safety == "safe_to_disable"

    assert by_id["networkmanager.service"].safety == "essential"


def test_autostart_collect_and_toggle(tmp_path):
    sys_dir = tmp_path / "xdg"
    usr_dir = tmp_path / "user"
    sys_dir.mkdir()
    usr_dir.mkdir()

    (sys_dir / "blueman.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Blueman\nExec=blueman-applet\n",
        encoding="utf-8",
    )
    (usr_dir / "custom.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Custom Sync\nExec=custom-sync\nHidden=false\n",
        encoding="utf-8",
    )

    items = sm.collect_autostart_apps(system_dir=sys_dir, user_dir=usr_dir)
    by_id = {it.id: it for it in items}
    assert by_id["blueman.desktop"].is_enabled is True
    assert by_id["custom.desktop"].is_enabled is True

    ok, _ = sm.set_autostart_enabled(by_id["blueman.desktop"], False, system_dir=sys_dir, user_dir=usr_dir)
    assert ok is True
    assert "Hidden=true" in (usr_dir / "blueman.desktop").read_text(encoding="utf-8")

    items_after = {it.id: it for it in sm.collect_autostart_apps(system_dir=sys_dir, user_dir=usr_dir)}
    assert items_after["blueman.desktop"].is_enabled is False

    ok2, _ = sm.set_autostart_enabled(items_after["blueman.desktop"], True, system_dir=sys_dir, user_dir=usr_dir)
    assert ok2 is True
    assert "Hidden=false" in (usr_dir / "blueman.desktop").read_text(encoding="utf-8")


def test_toggle_user_service_masks_when_globally_enabled():
    calls = []

    def fake_runner(cmd, **kwargs):
        calls.append(cmd)
        if cmd[:3] == ["systemctl", "--user", "is-enabled"]:
            return SimpleNamespace(returncode=0, stdout="enabled\n", stderr="")
        return SimpleNamespace(returncode=0, stdout="", stderr="")

    item = sm.ServiceItem(
        id="obex.service",
        name="obex",
        kind="user_service",
        description="OBEX",
        enabled_state="enabled",
        is_enabled=True,
        is_running=True,
        active_state="active (running)",
        safety="safe_to_disable",
    )
    ok, _ = sm.toggle_service_startup(item, False, runner=fake_runner)
    assert ok is True
    assert ["systemctl", "--user", "mask", "--now", "obex.service"] in calls


def test_toggle_system_service_uses_pkexec():
    calls = []

    def fake_runner(cmd, **kwargs):
        calls.append(cmd)
        return SimpleNamespace(returncode=0, stdout="", stderr="")

    item = sm.ServiceItem(
        id="bluetooth.service",
        name="bluetooth",
        kind="system_service",
        description="Bluetooth",
        enabled_state="enabled",
        is_enabled=True,
        is_running=True,
        active_state="active (running)",
        safety="safe_to_disable",
    )
    ok, _ = sm.toggle_service_startup(item, False, runner=fake_runner)
    assert ok is True
    assert calls[0][0] == "pkexec"
    assert "systemctl disable --now bluetooth.service" in calls[0][3]


def test_cleanup_stale_user_tmpfs_removes_pytest_dir(tmp_path, monkeypatch):
    monkeypatch.setenv("USER", "tester")
    stale = tmp_path / "pytest-of-tester" / "run1"
    stale.mkdir(parents=True)
    f = stale / "blob.bin"
    f.write_bytes(b"x" * 4096)

    freed_mb = sm.cleanup_stale_user_tmpfs(tmp_root=tmp_path)
    assert not (tmp_path / "pytest-of-tester").exists()
    assert freed_mb > 0
