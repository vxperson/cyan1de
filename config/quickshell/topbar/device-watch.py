#!/usr/bin/env python3
"""Send a notification when a USB device or a storage device is plugged in or pulled out."""
import ctypes, signal, subprocess, sys

APP = "cyan1de Devices"   # SoundFX picks the device sounds by this name


def describe(event):
    """(summary, body) for a udev event worth telling the user about, else None."""
    action, kind = event.get("ACTION"), event.get("DEVTYPE")
    if action not in ("add", "remove"):
        return None
    name = next((event[k] for k in ("ID_MODEL_FROM_DATABASE", "ID_MODEL", "ID_VENDOR_FROM_DATABASE", "ID_VENDOR")
                 if event.get(k)), "").replace("_", " ")
    if kind == "usb_device":
        if event.get("TYPE", "").startswith("9/"):      # hubs, including the ones inside docks
            return None
        storage = ":08" in event.get("ID_USB_INTERFACES", "")
        what = "USB drive" if storage else "USB device"
    elif kind == "disk":                                # SD cards, SATA and other non-USB disks
        if event.get("ID_BUS") == "usb" or "/virtual/" in event.get("DEVPATH", "/virtual/"):
            return None
        storage, what = True, "Storage device"
    else:
        return None
    body = name or "Unknown device"
    if action == "remove":
        return what + " removed", body
    return what + " connected", body + ("\nMount it from Files." if storage else "")


def events(lines):
    """udevadm prints one KEY=value block per event, separated by blank lines."""
    block = {}
    for line in lines:
        key, sep, value = line.rstrip("\n").partition("=")
        if sep:
            block[key] = value
        elif not line.strip() and block:
            yield block
            block = {}


def main():
    libc = ctypes.CDLL(None)
    die_with_parent = lambda: libc.prctl(1, signal.SIGTERM)   # PR_SET_PDEATHSIG: no strays
    die_with_parent()
    monitor = subprocess.Popen(
        ["udevadm", "monitor", "--udev", "--property", "--subsystem-match=usb/usb_device",
         "--subsystem-match=block/disk"],
        stdout=subprocess.PIPE, text=True, preexec_fn=die_with_parent)
    for event in events(monitor.stdout):
        found = describe(event)
        if found:
            subprocess.run(["notify-send", "-a", APP, "-i", "drive-removable-media", *found])


def selftest():
    usb = {"ACTION": "add", "DEVTYPE": "usb_device", "ID_MODEL": "Ultra_Fit", "ID_USB_INTERFACES": ":080650:"}
    assert describe(usb) == ("USB drive connected", "Ultra Fit\nMount it from Files.")
    assert describe(dict(usb, ACTION="remove", ID_USB_INTERFACES=":030101:")) == ("USB device removed", "Ultra Fit")
    assert describe(dict(usb, TYPE="9/0/1")) is None
    assert describe(dict(usb, ACTION="bind")) is None
    assert describe({"ACTION": "add", "DEVTYPE": "disk", "DEVPATH": "/devices/virtual/block/zram0"}) is None
    assert describe({"ACTION": "add", "DEVTYPE": "disk", "ID_BUS": "usb", "DEVPATH": "/devices/pci/x"}) is None
    assert list(events(["ACTION=add\n", "DEVTYPE=disk\n", "\n"])) == [{"ACTION": "add", "DEVTYPE": "disk"}]
    print("ok")


if __name__ == "__main__":
    selftest() if "--selftest" in sys.argv else main()
