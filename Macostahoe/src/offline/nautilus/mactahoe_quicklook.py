"""Enable Spacebar Quick Look previewing in Nautilus (GTK 4) for videos and files."""

from __future__ import annotations

import weakref

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, Gio, GObject, Gtk, Nautilus  # noqa: E402

_HOOKED_WINDOWS: weakref.WeakSet[Gtk.Window] = weakref.WeakSet()

_BLOCKED_TYPE_NAMES = {
    "AdwHeaderBar",
    "NautilusToolbar",
    "NautilusPathBar",
    "GtkPlacesSidebar",
    "GtkSearchBar",
    "AdwDialog",
    "GtkDialog",
}

_VIEW_TYPE_NAMES = {
    "NautilusFilesView",
    "NautilusListBase",
    "GtkColumnView",
    "GtkGridView",
    "GtkListView",
}

_MOD_MASK = (
    Gdk.ModifierType.CONTROL_MASK
    | Gdk.ModifierType.ALT_MASK
    | Gdk.ModifierType.SUPER_MASK
    | Gdk.ModifierType.SHIFT_MASK
)


def _descendants(widget: Gtk.Widget):
    child = widget.get_first_child()
    while child is not None:
        yield child
        yield from _descendants(child)
        child = child.get_next_sibling()


def _is_text_or_chrome_focus(window: Gtk.Window, focus: Gtk.Widget | None) -> bool:
    if focus is None:
        return False
    saw_view = False
    saw_control = False
    cur: Gtk.Widget | None = focus
    while cur is not None:
        tname = cur.__gtype__.name
        if isinstance(cur, (Gtk.Editable, Gtk.Text, Gtk.Popover, Gtk.HeaderBar)) or tname in _BLOCKED_TYPE_NAMES:
            return True
        if tname in _VIEW_TYPE_NAMES:
            saw_view = True
        elif not saw_view and isinstance(cur, (Gtk.Button, Gtk.ToggleButton, Gtk.MenuButton, Gtk.Switch, Gtk.CheckButton)):
            saw_control = True
        if cur is window:
            break
        cur = cur.get_parent()
    return saw_control and not saw_view


def _trigger_preview(window: Gtk.Window, focus: Gtk.Widget | None) -> bool:
    if focus is not None:
        try:
            if focus.activate_action("view.preview-selection", None):
                return True
        except Exception:
            pass

    for widget in _descendants(window):
        if widget.__gtype__.name not in _VIEW_TYPE_NAMES:
            continue
        if not widget.get_visible() or not widget.get_mapped():
            continue
        try:
            if widget.activate_action("view.preview-selection", None):
                return True
        except Exception:
            continue
    return False


def _on_key_pressed(
    _ctrl: Gtk.EventControllerKey,
    keyval: int,
    _keycode: int,
    state: Gdk.ModifierType,
    window: Gtk.Window,
) -> bool:
    if keyval not in (Gdk.KEY_space, Gdk.KEY_KP_Space):
        return False
    if state & _MOD_MASK:
        return False

    focus = window.get_focus()
    if _is_text_or_chrome_focus(window, focus):
        return False

    return _trigger_preview(window, focus)


def _hook_window(_application: Gtk.Application | None, window: Gtk.Window) -> None:
    if window.__gtype__.name != "NautilusWindow" or window in _HOOKED_WINDOWS:
        return
    _HOOKED_WINDOWS.add(window)
    keys = Gtk.EventControllerKey()
    keys.set_propagation_phase(Gtk.PropagationPhase.CAPTURE)
    keys.connect("key-pressed", _on_key_pressed, window)
    window.add_controller(keys)


class TahoeQuickLookSpacebar(GObject.GObject, Nautilus.ColumnProvider):
    """Bind Spacebar in Nautilus file views to trigger Quick Look preview."""

    def __init__(self) -> None:
        super().__init__()
        app = Gio.Application.get_default()
        if isinstance(app, Gtk.Application):
            app.connect_after("window-added", _hook_window)
            for win in app.get_windows():
                _hook_window(app, win)

    def get_columns(self):
        return []
