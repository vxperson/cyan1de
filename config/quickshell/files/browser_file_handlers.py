#!/usr/bin/env python3
"""Make Firefox open downloaded PDFs/images with the system default handler.

Firefox keeps its own per-MIME actions in each profile's handlers.json. An
action of 3 means "handle internally" (PDF.js/image viewer), which ignores the
XDG default. Switching supported types to action 2 ("use system default")
makes Firefox hand them to cyan1de Files.
"""
import json
import os
import sys

HOME = os.path.expanduser("~")
ROOTS = [
    os.path.join(HOME, ".config", "mozilla", "firefox"),
    os.path.join(HOME, ".mozilla", "firefox"),
    os.path.join(HOME, ".var", "app", "org.mozilla.firefox", ".mozilla", "firefox"),
    os.path.join(HOME, "snap", "firefox", "common", ".mozilla", "firefox"),
]
EXTERNAL = ["application/pdf", "image/webp", "image/avif", "image/jxl"]


def patch(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        return False
    if not isinstance(data, dict):
        return False
    mimes = data.get("mimeTypes")
    if not isinstance(mimes, dict):
        mimes = {}
        data["mimeTypes"] = mimes
    local = False
    for mime in EXTERNAL:
        entry = mimes.get(mime)
        if mime == "application/pdf":
            if not isinstance(entry, dict):
                mimes[mime] = {"action": 2, "extensions": ["pdf"]}
                local = True
            elif entry.get("action") == 3:
                entry["action"] = 2
                local = True
        elif isinstance(entry, dict) and entry.get("action") == 3:
            entry["action"] = 2
            local = True
    if not local:
        return False
    tmp = path + ".cyan1de.tmp"
    try:
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=1)
            f.write("\n")
        os.replace(tmp, path)
    except OSError:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        return False
    return True


def main():
    changed = []
    for root in ROOTS:
        try:
            names = os.listdir(root)
        except OSError:
            continue
        for name in names:
            path = os.path.join(root, name, "handlers.json")
            if os.path.isfile(path) and patch(path):
                changed.append(path)
    for p in changed:
        print(p)
    return 0


if __name__ == "__main__":
    sys.exit(main())
