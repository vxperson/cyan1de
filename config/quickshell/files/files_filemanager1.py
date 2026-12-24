#!/usr/bin/env python3
"""org.freedesktop.FileManager1 service for cyan1de Files.

Apps such as Firefox, Chromium, Teams and Discord ask the session bus to show
files or folders. This service forwards those requests to cyan1de Files via
toggle.sh so "Show in folder" opens cyan1de Files instead of Nautilus.
"""
import os
import subprocess
import urllib.parse

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

HOME = os.path.expanduser("~")
TOGGLE = os.path.join(HOME, ".config", "quickshell", "files", "toggle.sh")
SERVICE = "org.freedesktop.FileManager1"
PATH = "/org/freedesktop/FileManager1"


def uri_to_path(uri):
    text = str(uri or "")
    if text.startswith("file://"):
        try:
            return urllib.parse.unquote(urllib.parse.urlparse(text).path)
        except Exception:
            return ""
    if text.startswith("/"):
        return text
    return ""


class FileManager1(dbus.service.Object):
    def __init__(self, bus):
        super().__init__(bus, PATH)

    def _launch(self, paths):
        seen = set()
        for raw in paths[:8]:
            if not raw:
                continue
            p = os.path.abspath(raw)
            if p in seen:
                continue
            seen.add(p)
            try:
                subprocess.Popen(
                    [TOGGLE, p],
                    start_new_session=True,
                    stdin=subprocess.DEVNULL,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
            except Exception:
                pass

    def _open(self, uris, folders_only=False):
        paths = []
        for u in uris or []:
            p = uri_to_path(u)
            if not p:
                continue
            if folders_only:
                if os.path.isfile(p):
                    p = os.path.dirname(p)
                if not os.path.isdir(p):
                    continue
            else:
                if os.path.isdir(p) and not os.path.exists(p):
                    continue
            paths.append(p)
        self._launch(paths)

    @dbus.service.method(SERVICE, in_signature="ass", out_signature="")
    def ShowItems(self, uris, startup_id):
        self._open(uris, False)

    @dbus.service.method(SERVICE, in_signature="ass", out_signature="")
    def ShowFolders(self, uris, startup_id):
        self._open(uris, True)

    @dbus.service.method(SERVICE, in_signature="ass", out_signature="")
    def ShowItemProperties(self, uris, startup_id):
        self._open(uris, False)

    @dbus.service.method(SERVICE, in_signature="s", out_signature="")
    def ShowUri(self, uri):
        self._open([uri], False)

    @dbus.service.method(SERVICE, in_signature="as", out_signature="")
    def ShowUris(self, uris):
        self._open(uris, False)

    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="ss", out_signature="v")
    def Get(self, interface, prop):
        if str(prop) == "OpenLocations":
            return dbus.Array([], signature="s")
        if str(prop) == "OpenWindowsWithLocations":
            return dbus.Dictionary({}, signature="as")
        raise dbus.exceptions.DBusException("Unknown property")

    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="s", out_signature="a{sv}")
    def GetAll(self, interface):
        return dbus.Dictionary({
            "OpenLocations": dbus.Array([], signature="s"),
            "OpenWindowsWithLocations": dbus.Dictionary({}, signature="as"),
        }, signature="sv")


def main():
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    name = dbus.service.BusName(SERVICE, bus, do_not_queue=True,
                                allow_replacement=False, replace_existing=False)
    obj = FileManager1(bus)
    _ = (name, obj)
    GLib.MainLoop().run()


if __name__ == "__main__":
    main()
