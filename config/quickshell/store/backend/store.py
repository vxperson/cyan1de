#!/usr/bin/env python3
"""Backend for the cyan1de package store.

The QML frontend talks to this file through one short-lived Python process per
request.  List and detail commands return a single JSON document.  Package
operations stream JSON-lines so the store can show live progress and logs.

Sources: core, extra, multilib, the AUR and Flathub.

The backend deliberately keeps every expensive operation off the QML thread:
search uses a small thread pool for the network sources, icons are downloaded
and cached under XDG_CACHE_HOME/cyan1de/store, and installations are child
processes whose output is streamed back line by line.
"""

from __future__ import annotations

import argparse
import hashlib
import html
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

HOME = os.path.expanduser("~")
CONFIG_HOME = os.environ.get("XDG_CONFIG_HOME", os.path.join(HOME, ".config"))
CACHE_HOME = os.environ.get("XDG_CACHE_HOME", os.path.join(HOME, ".cache"))
SETTINGS_PATH = os.path.join(CONFIG_HOME, "quickshell", "store", "settings.json")
CACHE_ROOT = os.path.join(CACHE_HOME, "cyan1de", "store")
ICON_CACHE = os.path.join(CACHE_ROOT, "icons")
SHOT_CACHE = os.path.join(CACHE_ROOT, "screenshots")
HTTP_CACHE = os.path.join(CACHE_ROOT, "http")
AUR_CACHE = os.path.join(CACHE_ROOT, "aur")
ASKPASS_SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "askpass.sh")

FLATHUB_REPO = "https://flathub.org/repo/flathub.flatpakrepo"
FLATHUB_API = "https://flathub.org/api/v2"
AUR_RPC = "https://aur.archlinux.org/rpc/v5"
USER_AGENT = "cyan1de-store/2.0 (+https://github.com/lnxperson/cyan1de)"

OFFICIAL_REPOS = ("core", "extra", "multilib")
ALL_SOURCES = OFFICIAL_REPOS + ("aur", "flathub")
PRIORITY_GROUPS = ("official", "aur", "flathub")
DEFAULT_PRIORITY = ["official", "aur", "flathub"]
SETTINGS_VERSION = 3

DEFAULT_SETTINGS = {
    "version": SETTINGS_VERSION,
    "sources": {
        "core": True,
        "extra": True,
        "multilib": True,
        "aur": True,
        "flathub": True,
    },
    "sourcePriority": list(DEFAULT_PRIORITY),
    "aurHelper": "auto",
    "flatpakScope": "user",
    "flatpakRemote": "flathub",
    "privilege": "polkit",
    "sort": "relevance",
}

PROTECTED = {
    "base", "base-devel", "archlinux-keyring", "pacman", "pacman-mirrorlist",
    "glibc", "gcc-libs", "filesystem", "linux", "linux-firmware",
    "hyprland", "quickshell", "hyprpolkitagent", "hypridle",
    "xdg-desktop-portal", "xdg-desktop-portal-gtk",
    "xdg-desktop-portal-hyprland", "networkmanager", "pipewire",
    "pipewire-pulse", "wireplumber", "bluez", "bluez-utils",
    "systemd", "sudo", "polkit", "flatpak",
}

PRETTY_WORDS = {
    "libreoffice": "LibreOffice", "nextcloud": "Nextcloud",
    "keepassxc": "KeePassXC", "qbittorrent": "qBittorrent",
    "openshot": "OpenShot", "kdenlive": "Kdenlive", "obs": "OBS",
    "vscode": "VSCode", "gnome": "GNOME", "kde": "KDE", "gtk": "GTK",
    "qt": "Qt", "qt5": "Qt5", "qt6": "Qt6", "vlc": "VLC", "mpv": "mpv",
    "gimp": "GIMP", "ffmpeg": "FFmpeg", "nvidia": "NVIDIA", "amd": "AMD",
    "intel": "Intel", "llvm": "LLVM", "sql": "SQL", "ssh": "SSH",
    "vpn": "VPN", "pdf": "PDF", "iso": "ISO", "usb": "USB",
    "api": "API", "ide": "IDE", "gui": "GUI", "cli": "CLI", "sdk": "SDK",
    "gpu": "GPU", "cpu": "CPU", "dvd": "DVD", "mp3": "MP3", "flac": "FLAC",
    "hyprland": "Hyprland", "wayland": "Wayland", "x11": "X11",
}

ICON_ALIASES = {
    "code": "vscode",
    "visual-studio-code-bin": "vscode",
    "visual-studio-code": "vscode",
    "brave-bin": "brave-browser",
    "brave": "brave-browser",
    "obs-studio": "obs",
    "libreoffice-fresh": "libreoffice",
    "libreoffice-still": "libreoffice",
    "heroic-games-launcher-bin": "heroic-games-launcher",
    "zen-browser-bin": "zen-browser",
    "vesktop-bin": "vesktop",
    "python": "python3",
    "python3": "python3",
}

POPULAR_OFFICIAL = (
    "firefox", "chromium", "vlc", "gimp", "inkscape", "obs-studio",
    "blender", "libreoffice-fresh", "thunderbird", "telegram-desktop",
    "keepassxc", "qbittorrent", "neovim", "virt-manager", "gparted",
    "steam", "discord", "code", "mpv", "godot",
)

POPULAR_AUR = (
    "visual-studio-code-bin", "google-chrome", "brave-bin", "spotify",
    "slack-desktop", "zoom", "vesktop", "heroic-games-launcher-bin",
    "localsend-bin", "zen-browser-bin", "yay",
)

POPULAR_FLATHUB = (
    ("org.mozilla.firefox", "Firefox", "Fast, private and safe web browser"),
    ("com.spotify.Client", "Spotify", "Online music streaming"),
    ("com.discordapp.Discord", "Discord", "Group chat and voice"),
    ("org.gimp.GIMP", "GIMP", "Image editor"),
    ("org.blender.Blender", "Blender", "3D creation suite"),
    ("com.visualstudio.code", "Visual Studio Code", "Code editor"),
    ("org.videolan.VLC", "VLC", "Media player"),
    ("md.obsidian.Obsidian", "Obsidian", "Markdown notes"),
    ("org.telegram.desktop", "Telegram", "Messaging"),
    ("com.obsproject.Studio", "OBS Studio", "Recording and streaming"),
    ("org.libreoffice.LibreOffice", "LibreOffice", "Office suite"),
    ("net.lutris.Lutris", "Lutris", "Game manager"),
    ("org.kde.kdenlive", "Kdenlive", "Video editor"),
    ("org.audacityteam.Audacity", "Audacity", "Audio editor"),
)

ANSI_RE = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
NAME_RE = re.compile(r"^[A-Za-z0-9@._+~:-]{1,255}$")
SAFE_KEY_RE = re.compile(r"[^A-Za-z0-9._-]+")

_PROCESS_STATE = None
_DESKTOP_DATA = None
_REPO_MAP = None


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------

def emit(value):
    print(json.dumps(value, ensure_ascii=False), flush=True)


def fail(message):
    emit({"error": str(message)})
    return 1


def clean_text(value, limit=0):
    text = str(value or "")
    text = re.sub(r"(?i)<br\s*/?>", " ", text)
    text = re.sub(r"(?i)</(?:p|li|div|h[1-6])>", "\n", text)
    text = re.sub(r"<[^>]+>", "", text)
    text = html.unescape(text)
    text = text.replace("\u00a0", " ")
    text = re.sub(r"[ \t]+", " ", text)
    text = re.sub(r"\n{3,}", "\n\n", text).strip()
    if limit > 0 and len(text) > limit:
        text = text[: max(0, limit - 1)].rstrip() + "…"
    return text


def safe_text(value, limit=0):
    text = clean_text(value, limit)
    return text


def pretty_name(name):
    base = base_package(name)
    words = [word for word in re.split(r"[-_.]+", base) if word]
    pretty = []
    for word in words:
        low = word.lower()
        if low in PRETTY_WORDS:
            pretty.append(PRETTY_WORDS[low])
        elif re.fullmatch(r"\d+", word):
            pretty.append(word)
        else:
            pretty.append(word[:1].upper() + word[1:].lower())
    return " ".join(pretty) or str(name)


def base_package(name):
    base = str(name or "")
    for suffix in ("-appimage", "-app", "-desktop", "-launcher", "-debug",
                   "-bin", "-git", "-svn", "-hg", "-nightly"):
        if base.endswith(suffix) and len(base) > len(suffix):
            base = base[:-len(suffix)]
            break
    return base


def guess_icon_name(name):
    raw = str(name or "")
    base = base_package(raw)
    return ICON_ALIASES.get(raw) or ICON_ALIASES.get(base) or base


def protected(name):
    return str(name or "") in PROTECTED


def validate_name(name):
    value = str(name or "")
    if not NAME_RE.fullmatch(value) or value.startswith("-"):
        raise ValueError("Invalid package name: " + value)
    return value


def key_for(source, ident):
    return str(source or "") + "/" + str(ident or "")


def safe_key(value):
    return SAFE_KEY_RE.sub("_", str(value or ""))[:120]


def file_stamp(path):
    try:
        return int(os.path.getmtime(path))
    except OSError:
        return 0


def iso_stamp(path):
    stamp = file_stamp(path)
    if stamp <= 0:
        return ""
    return time.strftime("%Y-%m-%dT%H:%M:%S", time.localtime(stamp))


def run(command, timeout=30, env=None):
    merged = dict(os.environ)
    merged.update(env or {})
    merged.setdefault("LC_ALL", "C")
    merged.setdefault("GIT_TERMINAL_PROMPT", "0")
    try:
        return subprocess.run(
            command,
            capture_output=True,
            text=True,
            timeout=timeout,
            env=merged,
        )
    except (FileNotFoundError, subprocess.TimeoutExpired, OSError):
        return None


def command_ok(command, timeout=8):
    return shutil.which(command) is not None


# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------

def _copy_defaults():
    return json.loads(json.dumps(DEFAULT_SETTINGS))


PRIORITY_ALIASES = {
    "official": "official",
    "arch": "official",
    "arch_repos": "official",
    "arch-repos": "official",
    "repos": "official",
    "repositories": "official",
    "pacman": "official",
    "core": "official",
    "extra": "official",
    "multilib": "official",
    "aur": "aur",
    "flatpak": "flathub",
    "flathub": "flathub",
}


def normalize_source_priority(value):
    out = []
    if isinstance(value, (list, tuple)):
        for item in value:
            key = PRIORITY_ALIASES.get(str(item or "").strip().lower())
            if key and key not in out:
                out.append(key)
    for key in DEFAULT_PRIORITY:
        if key not in out:
            out.append(key)
    return out


def priority_order(settings=None):
    data = settings if isinstance(settings, dict) else load_settings()
    return normalize_source_priority(data.get("sourcePriority"))


def source_group(source):
    value = str(source or "").strip().lower()
    if value in OFFICIAL_REPOS or value in ("official", "pacman", "repo", "repos"):
        return "official"
    if value == "aur":
        return "aur"
    if value in ("flathub", "flatpak"):
        return "flathub"
    return ""


def load_settings():
    data = {}
    try:
        with open(SETTINGS_PATH, encoding="utf-8") as handle:
            data = json.load(handle)
    except Exception:
        data = {}

    merged = _copy_defaults()
    if not isinstance(data, dict):
        return merged

    legacy_pacman = None
    sources = data.get("sources")
    if isinstance(sources, dict):
        if "pacman" in sources:
            legacy_pacman = bool(sources.get("pacman"))
        for key in OFFICIAL_REPOS:
            if key in sources:
                merged["sources"][key] = bool(sources[key])
            elif legacy_pacman is not None:
                merged["sources"][key] = legacy_pacman
        if "aur" in sources:
            merged["sources"]["aur"] = bool(sources["aur"])
        if "flathub" in sources:
            merged["sources"]["flathub"] = bool(sources["flathub"])
        elif "flatpak" in sources:
            merged["sources"]["flathub"] = bool(sources["flatpak"])

    raw_priority = data.get("sourcePriority")
    if raw_priority is None:
        raw_priority = data.get("source_priority")
    merged["sourcePriority"] = normalize_source_priority(raw_priority)

    if data.get("aurHelper") in ("auto", "yay", "paru"):
        merged["aurHelper"] = data["aurHelper"]
    if data.get("flatpakScope") in ("user", "system"):
        merged["flatpakScope"] = data["flatpakScope"]
    if isinstance(data.get("flatpakRemote"), str) and data["flatpakRemote"].strip():
        merged["flatpakRemote"] = data["flatpakRemote"].strip()
    if data.get("privilege") in ("polkit", "password"):
        merged["privilege"] = data["privilege"]
    if data.get("sort") in ("relevance", "popularity", "name"):
        merged["sort"] = data["sort"]
    return merged


def save_settings(payload):
    current = load_settings()
    if not isinstance(payload, dict):
        payload = {}

    sources = payload.get("sources")
    if isinstance(sources, dict):
        for key in ALL_SOURCES:
            if key in sources:
                current["sources"][key] = bool(sources[key])
    if "sourcePriority" in payload or "source_priority" in payload:
        raw_priority = payload.get("sourcePriority")
        if raw_priority is None:
            raw_priority = payload.get("source_priority")
        current["sourcePriority"] = normalize_source_priority(raw_priority)
    if payload.get("aurHelper") in ("auto", "yay", "paru"):
        current["aurHelper"] = payload["aurHelper"]
    if payload.get("flatpakScope") in ("user", "system"):
        current["flatpakScope"] = payload["flatpakScope"]
    if isinstance(payload.get("flatpakRemote"), str) and payload["flatpakRemote"].strip():
        current["flatpakRemote"] = payload["flatpakRemote"].strip()
    if payload.get("privilege") in ("polkit", "password"):
        current["privilege"] = payload["privilege"]
    if payload.get("sort") in ("relevance", "popularity", "name"):
        current["sort"] = payload["sort"]
    current["version"] = SETTINGS_VERSION

    os.makedirs(os.path.dirname(SETTINGS_PATH), exist_ok=True)
    temporary = SETTINGS_PATH + ".tmp"
    with open(temporary, "w", encoding="utf-8") as handle:
        json.dump(current, handle, indent=2, ensure_ascii=False)
        handle.write("\n")
    os.replace(temporary, SETTINGS_PATH)
    return current


# ---------------------------------------------------------------------------
# HTTP and disk cache
# ---------------------------------------------------------------------------

def _cache_path(directory, name, extension=".json"):
    safe = safe_key(name)
    return os.path.join(directory, safe + extension)


def read_cache(path, ttl):
    try:
        if time.time() - os.path.getmtime(path) > ttl:
            return None
        with open(path, encoding="utf-8") as handle:
            return json.load(handle)
    except Exception:
        return None


def write_cache(path, value):
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        temporary = path + ".tmp"
        with open(temporary, "w", encoding="utf-8") as handle:
            json.dump(value, handle, ensure_ascii=False)
        os.replace(temporary, path)
    except Exception:
        pass


def http_json(url, timeout=10, payload=None, headers=None):
    request_headers = {
        "User-Agent": USER_AGENT,
        "Accept": "application/json",
    }
    if headers:
        request_headers.update(headers)
    data = None
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        request_headers["Content-Type"] = "application/json"
    request = urllib.request.Request(url, data=data, headers=request_headers)
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:
            return json.load(response)
    except Exception:
        return None


def _extension_for(url, content_type):
    lowered = (content_type or "").lower()
    if "svg" in lowered:
        return ".svg"
    if "webp" in lowered:
        return ".webp"
    if "jpeg" in lowered or "jpg" in lowered:
        return ".jpg"
    if "png" in lowered:
        return ".png"
    path = urllib.parse.urlparse(url).path.lower()
    for extension in (".png", ".jpg", ".jpeg", ".webp", ".svg"):
        if path.endswith(extension):
            return ".jpg" if extension == ".jpeg" else extension
    return ".img"


def _image_magic(data):
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return ".png"
    if data.startswith(b"\xff\xd8\xff"):
        return ".jpg"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return ".webp"
    head = data[:512].lstrip().lower()
    if head.startswith(b"<?xml") or head.startswith(b"<svg") or b"<svg" in head:
        return ".svg"
    return ""


def cached_image(directory, name):
    safe = safe_key(name)
    for extension in (".png", ".jpg", ".webp", ".svg", ".img"):
        candidate = os.path.join(directory, safe + extension)
        if os.path.isfile(candidate) and os.path.getsize(candidate) > 0:
            return candidate
    return ""


def download_image(url, directory, name, max_bytes=8 * 1024 * 1024):
    if not isinstance(url, str) or not url.lower().startswith(("http://", "https://")):
        return ""
    existing = cached_image(directory, name)
    if existing:
        return existing

    request = urllib.request.Request(url, headers={
        "User-Agent": USER_AGENT,
        "Accept": "image/png,image/jpeg,image/webp,image/svg+xml,image/*;q=0.8",
    })
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            content_type = response.headers.get("Content-Type", "")
            data = response.read(max_bytes + 1)
    except Exception:
        return ""
    if not data or len(data) > max_bytes:
        return ""

    extension = _image_magic(data) or _extension_for(url, content_type)
    if extension == ".img":
        return ""
    path = os.path.join(directory, safe_key(name) + extension)
    temporary = path + ".tmp"
    try:
        os.makedirs(directory, exist_ok=True)
        with open(temporary, "wb") as handle:
            handle.write(data)
        os.replace(temporary, path)
        return path
    except Exception:
        try:
            os.unlink(temporary)
        except OSError:
            pass
        return ""


def icon_source(source, ident, url):
    """Return a local cached path when possible, otherwise the remote URL."""
    local = cached_image(ICON_CACHE, icon_key(source, ident))
    if local:
        return local
    return url or ""


def icon_key(source, ident):
    return safe_key(source) + "-" + safe_key(ident)


def icon_cache_payload(items):
    def fetch(item):
        if not isinstance(item, dict):
            return None
        source = str(item.get("source", ""))
        ident = str(item.get("id", ""))
        url = str(item.get("url", ""))
        if not source or not ident or not url:
            return None
        path = download_image(url, ICON_CACHE, icon_key(source, ident))
        return (key_for(source, ident), path) if path else None

    result = {}
    with ThreadPoolExecutor(max_workers=6) as pool:
        for item in pool.map(fetch, items[:48]):
            if item:
                result[item[0]] = item[1]
    return result


# ---------------------------------------------------------------------------
# pacman and desktop metadata
# ---------------------------------------------------------------------------

def parse_blocks(text, separator="\n\n"):
    blocks = []
    for block in str(text or "").strip().split(separator):
        if not block.strip():
            continue
        fields = {}
        last = None
        for line in block.splitlines():
            match = re.match(r"^([^:]+?)\s*:\s*(.*)$", line)
            if match:
                last = match.group(1).strip()
                fields[last] = match.group(2).strip()
            elif last and line.strip():
                fields[last] += " " + line.strip()
        if fields:
            blocks.append(fields)
    return blocks


def pacman_state():
    global _PROCESS_STATE
    if _PROCESS_STATE is not None:
        return _PROCESS_STATE

    versions = {}
    result = run(["pacman", "-Q"], timeout=30)
    if result and result.returncode == 0:
        for line in result.stdout.splitlines():
            fields = line.split(None, 1)
            if len(fields) == 2:
                versions[fields[0]] = fields[1].strip()

    foreign = set()
    result = run(["pacman", "-Qm"], timeout=30)
    if result and result.returncode == 0:
        for line in result.stdout.splitlines():
            fields = line.split()
            if fields:
                foreign.add(fields[0])

    explicit = set()
    result = run(["pacman", "-Qe"], timeout=30)
    if result and result.returncode == 0:
        for line in result.stdout.splitlines():
            fields = line.split()
            if fields:
                explicit.add(fields[0])

    _PROCESS_STATE = {
        "versions": versions,
        "foreign": foreign,
        "explicit": explicit,
    }
    return _PROCESS_STATE


def vercmp(left, right):
    result = run(["vercmp", str(left or ""), str(right or "")], timeout=5)
    if result and result.returncode == 0:
        try:
            return int(result.stdout.strip())
        except ValueError:
            pass
    return 0


def pacman_conf_repos():
    active = set()
    disabled = set()
    try:
        with open("/etc/pacman.conf", encoding="utf-8", errors="ignore") as handle:
            for line in handle:
                active_match = re.match(r"^\s*\[([^\]]+)\]\s*$", line)
                if active_match:
                    active.add(active_match.group(1).strip())
                    continue
                disabled_match = re.match(r"^\s*#\s*\[([^\]]+)\]\s*$", line)
                if disabled_match:
                    disabled.add(disabled_match.group(1).strip())
    except Exception:
        pass
    return active, disabled


def repo_statuses(counts=True):
    active, disabled = pacman_conf_repos()
    counts_by_repo = {}
    if counts:
        for family in sync_repo_map().values():
            counts_by_repo[family] = counts_by_repo.get(family, 0) + 1

    repos = []
    for repo in OFFICIAL_REPOS:
        database = os.path.join("/var/lib/pacman/sync", repo + ".db")
        enabled = repo in active
        synced = os.path.isfile(database) and os.path.getsize(database) > 0
        if not enabled:
            status = "disabled"
            detail = "Enable [" + repo + "] in /etc/pacman.conf, then run pacman -Sy."
        elif not synced:
            status = "not-synced"
            detail = "Repository is enabled but its sync database is missing. Refresh databases."
        else:
            status = "healthy"
            detail = "Ready"
        if repo == "multilib" and not enabled:
            detail = ("Multilib is disabled. Uncomment [multilib] and its Include line "
                      "in /etc/pacman.conf, then refresh databases.")
        repos.append({
            "id": repo,
            "label": repo,
            "enabled": enabled,
            "synced": synced,
            "available": enabled and synced,
            "status": status,
            "detail": detail,
            "packages": counts_by_repo.get(repo, 0),
            "lastSync": iso_stamp(database),
        })
    return repos


def sync_repo_map():
    """Map every syncable package name to core, extra or multilib.

    Derivatives such as CachyOS list their own repositories above Arch's, and
    pacman installs from those, so they have to count as official too.
    """
    global _REPO_MAP
    if _REPO_MAP is not None:
        return _REPO_MAP
    upstream = {}
    derived = {}
    result = run(["pacman", "-Sl"], timeout=30)
    if result and result.returncode == 0:
        for line in result.stdout.splitlines():
            fields = line.split()
            if len(fields) < 2:
                continue
            repo, name = fields[0], fields[1]
            if repo in OFFICIAL_REPOS:
                upstream.setdefault(name, repo)
            else:
                family = next((known for known in ("core", "multilib")
                               if known in repo), "extra")
                derived.setdefault(name, family)
    _REPO_MAP = {**derived, **upstream}
    return _REPO_MAP


def read_desktop(path):
    name = ""
    icon = ""
    exec_line = ""
    no_display = False
    try:
        in_entry = False
        with open(path, encoding="utf-8", errors="ignore") as handle:
            for line in handle:
                stripped = line.strip()
                if stripped.startswith("[") and stripped.endswith("]"):
                    in_entry = stripped == "[Desktop Entry]"
                    continue
                if not in_entry or "=" not in stripped:
                    continue
                key, value = stripped.split("=", 1)
                if key == "Name" and not name:
                    name = value.strip()
                elif key == "Icon" and not icon:
                    icon = value.strip()
                elif key == "Exec" and not exec_line:
                    exec_line = value.strip()
                elif key == "NoDisplay":
                    no_display = value.strip().lower() == "true"
    except Exception:
        pass
    return {
        "name": name,
        "icon": icon,
        "exec": exec_line,
        "noDisplay": no_display,
    }


def desktop_metadata():
    """Map installed packages to their desktop entries in one pacman call."""
    global _DESKTOP_DATA
    if _DESKTOP_DATA is not None:
        return _DESKTOP_DATA
    by_package = {}
    by_stem = {}
    desktop_root = "/usr/share/applications"
    fetch = run(["pacman", "-Ql"], timeout=60)
    if fetch and fetch.returncode == 0:
        for line in fetch.stdout.splitlines():
            fields = line.split(None, 1)
            if len(fields) != 2:
                continue
            package, path = fields
            if not path.startswith(desktop_root + "/") or not path.endswith(".desktop"):
                continue
            info = read_desktop(path)
            if not info["name"] or info["noDisplay"]:
                continue
            info["file"] = path
            info["desktopId"] = os.path.basename(path)[:-8]
            by_package.setdefault(package, info)
            by_stem.setdefault(base_package(os.path.basename(path)[:-8]), info)

    # Uninstalled lookups can still match a desktop file stem, which is a good
    # heuristic for packages that ship GUI applications without being installed.
    for root in ("/usr/share/applications",
                 os.path.join(HOME, ".local", "share", "applications")):
        try:
            for entry in os.listdir(root):
                if not entry.endswith(".desktop"):
                    continue
                path = os.path.join(root, entry)
                info = read_desktop(path)
                if not info["name"] or info["noDisplay"]:
                    continue
                info["file"] = path
                info["desktopId"] = entry[:-8]
                by_stem.setdefault(base_package(entry[:-8]), info)
        except OSError:
            pass
    _DESKTOP_DATA = (by_package, by_stem)
    return _DESKTOP_DATA


def desktop_for(package, desktop_data):
    by_package, by_stem = desktop_data
    info = by_package.get(package)
    if info:
        return info
    return by_stem.get(base_package(package))


def app_from_desktop(package, desktop_data):
    info = desktop_for(package, desktop_data)
    if not info:
        return None
    return {
        "name": info.get("name") or pretty_name(package),
        "icon": info.get("icon") or guess_icon_name(package),
        "desktopFile": info.get("file", ""),
        "desktopId": info.get("desktopId", ""),
        "exec": info.get("exec", ""),
    }


def pacman_search(query, limit=90):
    procedure = ["pacman", "-Ss", "--", str(query)]
    result = run(procedure, timeout=25)
    if not result or result.returncode != 0:
        result = run(["pacman", "-Ss", "--", re.escape(str(query))], timeout=25)
    if not result or result.returncode != 0:
        return []

    state = pacman_state()
    installed = state["versions"]
    desktop_data = desktop_metadata()
    repo_by_package = sync_repo_map()
    apps = []
    seen = set()
    current = None
    header = re.compile(
        r"^(\S+)/(\S+)\s+(\S+)(?:\s+\((.*?)\))?(?:\s+\[installed(?::\s*([^\]]+))?\])?\s*$"
    )

    for line in result.stdout.splitlines():
        match = header.match(line)
        if match:
            repo, name, version, group, installed_version = match.groups()
            if name in seen:
                current = None
                continue
            seen.add(name)
            repo = repo_by_package.get(name, repo)
            desktop = app_from_desktop(name, desktop_data)
            is_installed = name in installed
            current = {
                "source": repo,
                "repo": repo,
                "id": name,
                "name": (desktop or {}).get("name") or pretty_name(name),
                "summary": "",
                "description": "",
                "version": version,
                "installedVersion": installed_version or installed.get(name, ""),
                "installed": is_installed,
                "installable": True,
                "protected": protected(name),
                "group": group or "",
                "icon": (desktop or {}).get("icon") or guess_icon_name(name),
                "iconUrl": "",
                "desktopFile": (desktop or {}).get("desktopFile", ""),
                "desktopId": (desktop or {}).get("desktopId", ""),
                "updateAvailable": bool(is_installed and installed_version
                                        and installed_version != version),
                "popularity": 0,
                "votes": 0,
                "installs": 0,
            }
            apps.append(current)
            if len(apps) >= limit:
                break
        elif current is not None and line.startswith(" ") and line.strip():
            text = line.strip()
            if not current["summary"]:
                current["summary"] = clean_text(text, 220)
                current["description"] = current["summary"]
            else:
                current["description"] = clean_text(
                    current["description"] + " " + text, 700)
    return apps


def official_info(name):
    name = validate_name(name)
    result = run(["pacman", "-Si", "--", name], timeout=20)
    fields = {}
    if result and result.returncode == 0:
        blocks = parse_blocks(result.stdout)
        if blocks:
            fields = blocks[0]
    if not fields:
        result = run(["pacman", "-Qi", "--", name], timeout=20)
        if result and result.returncode == 0:
            blocks = parse_blocks(result.stdout)
            if blocks:
                fields = blocks[0]
    if not fields:
        return None

    state = pacman_state()
    repo_by_package = sync_repo_map()
    desktop_data = desktop_metadata()
    desktop = app_from_desktop(name, desktop_data)
    installed = name in state["versions"]
    source = "aur" if name in state["foreign"] else repo_by_package.get(name, "local")
    repo = fields.get("Repository", "") or source
    version = fields.get("Version", "")
    installed_version = state["versions"].get(name, "")
    return {
        "source": source,
        "repo": repo,
        "id": name,
        "name": (desktop or {}).get("name") or pretty_name(name),
        "summary": clean_text(fields.get("Description", ""), 700),
        "description": clean_text(fields.get("Description", ""), 3000),
        "version": version,
        "installedVersion": installed_version,
        "installed": installed,
        "installable": source in OFFICIAL_REPOS,
        "protected": protected(name),
        "arch": fields.get("Architecture", ""),
        "url": fields.get("URL", ""),
        "licenses": fields.get("Licenses", ""),
        "groups": fields.get("Groups", ""),
        "size": fields.get("Installed Size", ""),
        "downloadSize": fields.get("Download Size", ""),
        "packager": fields.get("Packager", ""),
        "buildDate": fields.get("Build Date", ""),
        "depends": clean_text(fields.get("Depends On", ""), 800),
        "optionalDeps": clean_text(fields.get("Optional Deps", ""), 1200),
        "maintainer": fields.get("Packager", ""),
        "icon": (desktop or {}).get("icon") or guess_icon_name(name),
        "iconUrl": "",
        "desktopFile": (desktop or {}).get("desktopFile", ""),
        "desktopId": (desktop or {}).get("desktopId", ""),
        "screenshots": [],
        "updateAvailable": bool(installed and installed_version and version
                                and vercmp(installed_version, version) < 0),
        "popularity": 0,
        "votes": 0,
        "installs": 0,
    }


# ---------------------------------------------------------------------------
# AUR
# ---------------------------------------------------------------------------

def detect_aur_helper(preferred="auto"):
    if preferred in ("yay", "paru") and shutil.which(preferred):
        return preferred
    for candidate in ("yay", "paru"):
        if shutil.which(candidate):
            return candidate
    return ""


def aur_mode(preferred="auto"):
    helper = detect_aur_helper(preferred)
    if helper:
        return helper
    if shutil.which("git") and shutil.which("makepkg"):
        return "makepkg"
    return ""


def aur_rpc_search(query):
    cache_path = _cache_path(os.path.join(HTTP_CACHE, "aur"), "search-" + str(query))
    cached = read_cache(cache_path, 600)
    if cached is not None:
        return cached
    url = (AUR_RPC + "/search/" + urllib.parse.quote(str(query))
           + "?by=name-desc&limit=80")
    data = http_json(url, timeout=10)
    results = data.get("results", []) if isinstance(data, dict) else []
    if results:
        write_cache(cache_path, results)
    return results


def aur_rpc_info(names):
    if not names:
        return []
    pairs = [("arg[]", name) for name in names]
    url = AUR_RPC + "/info?" + urllib.parse.urlencode(pairs)
    data = http_json(url, timeout=10)
    return data.get("results", []) if isinstance(data, dict) else []


def aur_record(item, mode):
    name = str(item.get("Name", ""))
    state = pacman_state()
    desktop_data = desktop_metadata()
    desktop = app_from_desktop(name, desktop_data)
    installed_version = state["versions"].get(name, "")
    version = str(item.get("Version", ""))
    return {
        "source": "aur",
        "repo": "aur",
        "id": name,
        "name": (desktop or {}).get("name") or pretty_name(name),
        "summary": clean_text(item.get("Description", ""), 700),
        "description": clean_text(item.get("Description", ""), 3000),
        "version": version,
        "installedVersion": installed_version,
        "installed": name in state["versions"],
        "installable": bool(mode),
        "protected": protected(name),
        "votes": int(item.get("NumVotes", 0) or 0),
        "popularity": float(item.get("Popularity", 0) or 0),
        "installs": 0,
        "outOfDate": item.get("OutOfDate") is not None,
        "maintainer": item.get("Maintainer") or "orphan",
        "url": item.get("URL") or "",
        "packageBase": item.get("PackageBase") or name,
        "firstSubmitted": item.get("FirstSubmitted") or 0,
        "lastModified": item.get("LastModified") or 0,
        "keywords": item.get("Keywords") or [],
        "licenses": item.get("License") or [],
        "depends": clean_text(", ".join(item.get("Depends") or []), 800),
        "icon": (desktop or {}).get("icon") or guess_icon_name(name),
        "iconUrl": "",
        "desktopFile": (desktop or {}).get("desktopFile", ""),
        "desktopId": (desktop or {}).get("desktopId", ""),
        "screenshots": [],
        "updateAvailable": bool(installed_version and version
                                and vercmp(installed_version, version) < 0),
    }


def aur_search(query, mode):
    return [aur_record(item, mode) for item in aur_rpc_search(query)[:80]]


def aur_info(name, mode):
    name = validate_name(name)
    results = aur_rpc_info([name])
    if not results:
        return None
    item = results[0]
    record = aur_record(item, mode)
    state = pacman_state()
    record["installed"] = name in state["versions"]
    record["installedVersion"] = state["versions"].get(name, "")
    if not record["installedVersion"]:
        record["updateAvailable"] = False
    return record


# ---------------------------------------------------------------------------
# Flatpak / Flathub
# ---------------------------------------------------------------------------

def flatpak_version():
    if not shutil.which("flatpak"):
        return ""
    result = run(["flatpak", "--version"], timeout=8)
    return result.stdout.strip() if result and result.returncode == 0 else ""


def flatpak_remotes():
    remotes = []
    if not shutil.which("flatpak"):
        return remotes
    for scope in ("user", "system"):
        result = run(["flatpak", "remotes", "--" + scope], timeout=12)
        if not result or result.returncode != 0:
            continue
        for line in result.stdout.splitlines():
            fields = re.split(r"\s{2,}|\t", line.strip())
            if not fields or not fields[0]:
                continue
            name = fields[0].strip()
            url = fields[1].strip() if len(fields) > 1 else ""
            remotes.append({"name": name, "url": url, "scope": scope})
    return remotes


def flatpak_list_scope(scope):
    if not shutil.which("flatpak"):
        return []
    result = run([
        "flatpak", "list", "--app", "--" + scope,
        "--columns=application,name,version,origin,branch",
    ], timeout=20)
    apps = []
    if result and result.returncode == 0:
        for line in result.stdout.splitlines():
            fields = line.split("\t")
            if not fields or not fields[0].strip():
                continue
            app_id = fields[0].strip()
            apps.append({
                "source": "flathub",
                "repo": "flathub",
                "scope": scope,
                "id": app_id,
                "name": fields[1].strip() if len(fields) > 1 and fields[1].strip() else app_id,
                "summary": "Installed Flatpak app",
                "description": "Installed Flatpak app from " + (fields[3].strip() if len(fields) > 3 else "Flathub") + ".",
                "version": fields[2].strip() if len(fields) > 2 else "",
                "branch": fields[4].strip() if len(fields) > 4 else "",
                "origin": fields[3].strip() if len(fields) > 3 else "flathub",
                "installed": True,
                "installedVersion": fields[2].strip() if len(fields) > 2 else "",
                "installable": True,
                "protected": False,
                "icon": flatpak_local_icon(app_id),
                "iconUrl": "",
                "desktopId": app_id + ".desktop",
                "screenshots": [],
                "updateAvailable": False,
                "popularity": 0,
                "votes": 0,
                "installs": 0,
                "isApp": True,
            })
    return apps


def flatpak_local_icon(app_id):
    roots = (
        os.path.join(HOME, ".local", "share", "flatpak"),
        "/var/lib/flatpak",
        os.path.join(HOME, ".local", "share", "flatpak", "exports"),
        "/var/lib/flatpak/exports",
    )
    candidates = []
    for root in roots:
        for pattern in (
            os.path.join(root, "appstream", "*", "*", "*", "active", "icons", "128x128", app_id + ".png"),
            os.path.join(root, "appstream", "*", "*", "*", "icons", "128x128", app_id + ".png"),
            os.path.join(root, "exports", "share", "icons", "hicolor", "128x128", "apps", app_id + ".png"),
            os.path.join(root, "exports", "share", "icons", "hicolor", "scalable", "apps", app_id + ".svg"),
            os.path.join(root, "app", app_id, "*", "active", "export", "share", "icons", "hicolor", "128x128", "apps", app_id + ".png"),
        ):
            import glob
            candidates.extend(glob.glob(pattern))
    if not candidates:
        return ""
    candidates.sort(key=lambda item: (item.endswith(".svg"), -os.path.getsize(item)
                                      if os.path.exists(item) else 0))
    return candidates[0]


def flatpak_installed_all():
    apps = flatpak_list_scope("user") + flatpak_list_scope("system")
    return {app["id"]: app for app in apps}, apps


def flatpak_scope_for(app_id):
    result = run(["flatpak", "list", "--app", "--columns=application,installation"], timeout=15)
    if result and result.returncode == 0:
        for line in result.stdout.splitlines():
            fields = line.split("\t")
            if len(fields) >= 2 and fields[0].strip() == app_id:
                value = fields[1].strip().lower()
                if value in ("user", "system"):
                    return value
    for scope in ("user", "system"):
        for app in flatpak_list_scope(scope):
            if app["id"] == app_id:
                return scope
    return ""


def flathub_search(query):
    cache_path = _cache_path(os.path.join(HTTP_CACHE, "flathub"), "search-" + str(query))
    cached = read_cache(cache_path, 600)
    if cached is not None:
        hits = cached
    else:
        data = http_json(FLATHUB_API + "/search", timeout=10, payload={"query": str(query)})
        hits = data.get("hits", []) if isinstance(data, dict) else []
        if hits:
            write_cache(cache_path, hits)

    installed, _ = flatpak_installed_all()
    apps = []
    for hit in hits[:60]:
        app_id = str(hit.get("app_id", "") or "")
        if not app_id:
            continue
        icon_url = str(hit.get("icon", "") or "")
        icon = icon_source("flathub", app_id, icon_url)
        local = installed.get(app_id)
        apps.append({
            "source": "flathub",
            "repo": "flathub",
            "scope": local.get("scope", "") if local else "",
            "id": app_id,
            "name": str(hit.get("name") or app_id),
            "summary": clean_text(hit.get("summary", ""), 240),
            "description": clean_text(hit.get("description", ""), 1400),
            "version": "",
            "installedVersion": local.get("version", "") if local else "",
            "installed": bool(local),
            "installable": shutil.which("flatpak") is not None,
            "protected": False,
            "maintainer": str(hit.get("developer_name") or ""),
            "url": "",
            "licenses": str(hit.get("project_license") or ""),
            "categories": hit.get("main_categories") or [],
            "installs": int(hit.get("installs_last_month", 0) or 0),
            "votes": int(hit.get("favorites_count", 0) or 0),
            "popularity": float(hit.get("trending", 0) or 0),
            "outOfDate": False,
            "verified": bool(hit.get("verification_verified")),
            "icon": icon,
            "iconUrl": icon_url,
            "desktopId": app_id + ".desktop",
            "desktopFile": "",
            "screenshots": [],
            "updateAvailable": False,
            "isApp": True,
        })
    return apps


def flathub_info(app_id):
    cache_path = _cache_path(os.path.join(HTTP_CACHE, "flathub-info"), app_id)
    data = read_cache(cache_path, 1800)
    if data is None:
        data = http_json(FLATHUB_API + "/appstream/" + urllib.parse.quote(app_id), timeout=12)
        if isinstance(data, dict):
            write_cache(cache_path, data)
    if not isinstance(data, dict):
        return None

    installed, _ = flatpak_installed_all()
    local = installed.get(app_id)
    icon_url = str(data.get("icon", "") or "")
    icon = icon_source("flathub", app_id, icon_url)
    scope = local.get("scope", "") if local else ""

    shots = []
    for shot in (data.get("screenshots") or [])[:3]:
        sizes = shot.get("sizes") or []
        source = ""
        for preferred in ("1248x702", "1504x846", "752x423", "624x351"):
            for size in sizes:
                if str(size.get("width")) + "x" + str(size.get("height")) == preferred:
                    source = str(size.get("src", "") or "")
                    break
            if source:
                break
        if not source and sizes:
            source = str(sizes[-1].get("src", "") or "")
        if source:
            local_path = download_image(
                source, SHOT_CACHE,
                "flathub-" + safe_key(app_id) + "-" + str(len(shots)))
            shots.append(local_path or source)

    releases = data.get("releases") or []
    version = str(releases[0].get("version", "")) if releases else ""
    urls = data.get("urls") or {}
    return {
        "source": "flathub",
        "repo": "flathub",
        "scope": scope,
        "id": app_id,
        "name": str(data.get("name") or app_id),
        "summary": clean_text(data.get("summary", ""), 500),
        "description": clean_text(data.get("description", ""), 4000),
        "version": version,
        "installedVersion": local.get("version", "") if local else "",
        "installed": bool(local),
        "installable": shutil.which("flatpak") is not None,
        "protected": False,
        "maintainer": str(data.get("developer_name") or ""),
        "url": str(urls.get("homepage", "") or ""),
        "licenses": str(data.get("project_license") or ""),
        "categories": data.get("categories") or [],
        "installs": 0,
        "votes": 0,
        "popularity": 0,
        "outOfDate": bool(data.get("is_eol")),
        "verified": bool((data.get("metadata") or {}).get("flathub::verification::verified")),
        "icon": icon,
        "iconUrl": icon_url,
        "desktopId": app_id + ".desktop",
        "desktopFile": "",
        "screenshots": shots,
        "updateAvailable": False,
        "isApp": True,
    }


def ensure_flatpak_remote(remote, scope, auth_env=None, password=""):
    if not shutil.which("flatpak"):
        return False
    remotes = flatpak_remotes()
    if any(item["name"] == remote and item["scope"] == scope for item in remotes):
        return True
    command = ["flatpak", "remote-add", "--if-not-exists", "--" + scope, remote, FLATHUB_REPO]
    if scope == "system":
        command = privileged(command)
    result = run(command, timeout=90, env=auth_env)
    return bool(result and result.returncode == 0)


# ---------------------------------------------------------------------------
# Lists
# ---------------------------------------------------------------------------

def official_popular():
    mode = aur_mode(load_settings().get("aurHelper", "auto"))
    desktop_data = desktop_metadata()
    state = pacman_state()
    repo_by_package = sync_repo_map()
    names = [name for name in POPULAR_OFFICIAL]
    result = run(["pacman", "-Si", "--"] + names, timeout=30)
    text = result.stdout if result and result.returncode == 0 else ""
    if not text:
        pieces = []
        for name in names:
            probe = run(["pacman", "-Si", "--", name], timeout=12)
            if probe and probe.returncode == 0:
                pieces.append(probe.stdout)
        text = "\n\n".join(pieces)

    apps = []
    seen = set()
    for fields in parse_blocks(text):
        name = fields.get("Name", "")
        repo = repo_by_package.get(name, "")
        if not repo or name in seen:
            continue
        seen.add(name)
        desktop = app_from_desktop(name, desktop_data)
        installed = name in state["versions"]
        version = fields.get("Version", "")
        apps.append({
            "source": repo,
            "repo": repo,
            "id": name,
            "name": (desktop or {}).get("name") or pretty_name(name),
            "summary": clean_text(fields.get("Description", ""), 220),
            "description": clean_text(fields.get("Description", ""), 700),
            "version": version,
            "installedVersion": state["versions"].get(name, ""),
            "installed": installed,
            "installable": True,
            "protected": protected(name),
            "arch": fields.get("Architecture", ""),
            "size": fields.get("Installed Size", ""),
            "downloadSize": fields.get("Download Size", ""),
            "maintainer": fields.get("Packager", ""),
            "url": fields.get("URL", ""),
            "licenses": fields.get("Licenses", ""),
            "icon": (desktop or {}).get("icon") or guess_icon_name(name),
            "iconUrl": "",
            "desktopFile": (desktop or {}).get("desktopFile", ""),
            "desktopId": (desktop or {}).get("desktopId", ""),
            "screenshots": [],
            "updateAvailable": bool(installed and version
                                    and vercmp(state["versions"].get(name, ""), version) < 0),
            "popularity": 0,
            "votes": 0,
            "installs": 0,
        })
    order = {name: index for index, name in enumerate(names)}
    apps.sort(key=lambda app: order.get(app["id"], 999))
    return apps


def aur_popular():
    mode = aur_mode(load_settings().get("aurHelper", "auto"))
    items = aur_rpc_info(list(POPULAR_AUR))
    if not items:
        return []
    return [aur_record(item, mode) for item in items]


def flathub_lookup(app_id):
    cache_path = _cache_path(os.path.join(HTTP_CACHE, "flathub-lookup"), app_id)
    cached = read_cache(cache_path, 3600)
    if cached is not None:
        return cached
    data = http_json(FLATHUB_API + "/search", timeout=10,
                     payload={"query": str(app_id)})
    hits = data.get("hits", []) if isinstance(data, dict) else []
    chosen = None
    for hit in hits:
        if str(hit.get("app_id", "")) == str(app_id):
            chosen = hit
            break
    if chosen is None and hits:
        chosen = hits[0]
    if chosen is not None:
        write_cache(cache_path, chosen)
        return chosen
    return {}


def flathub_popular():
    installed, _ = flatpak_installed_all()

    def build(entry):
        app_id, name, summary = entry
        local = installed.get(app_id)
        hit = flathub_lookup(app_id)
        icon_url = str(hit.get("icon", "") or
                       ("https://dl.flathub.org/media/icons/128x128/"
                        + app_id + ".png"))
        return {
            "source": "flathub",
            "repo": "flathub",
            "scope": local.get("scope", "") if local else "",
            "id": app_id,
            "name": name,
            "summary": summary,
            "description": summary,
            "version": "",
            "installedVersion": local.get("version", "") if local else "",
            "installed": bool(local),
            "installable": shutil.which("flatpak") is not None,
            "protected": False,
            "maintainer": str(hit.get("developer_name") or ""),
            "url": "",
            "licenses": str(hit.get("project_license") or ""),
            "categories": hit.get("main_categories") or [],
            "installs": int(hit.get("installs_last_month", 0) or 0),
            "votes": int(hit.get("favorites_count", 0) or 0),
            "popularity": round(float(hit.get("trending", 0) or 0), 3),
            "outOfDate": False,
            "verified": bool(hit.get("verification_verified")),
            "icon": icon_source("flathub", app_id, icon_url),
            "iconUrl": icon_url,
            "desktopId": app_id + ".desktop",
            "desktopFile": "",
            "screenshots": [],
            "updateAvailable": False,
            "isApp": True,
        }

    with ThreadPoolExecutor(max_workers=6) as pool:
        return list(pool.map(build, POPULAR_FLATHUB))


def interleave(groups):
    result = []
    longest = max((len(group) for group in groups), default=0)
    for index in range(longest):
        for group in groups:
            if index < len(group):
                result.append(group[index])
    return result


def ordered_priority_apps(results, settings=None):
    """Flatten source result groups in the configured priority order.

    Official repositories are treated as one source group (with core/extra/
    multilib interleaved inside it), followed by AUR and Flathub according to
    the user's sourcePriority list.
    """
    data = results if isinstance(results, dict) else {}
    ordered = []
    for key in priority_order(settings):
        if key == "official":
            official = data.get("official") or []
            repo_groups = []
            for repo in OFFICIAL_REPOS:
                repo_apps = [app for app in official
                             if app.get("source") == repo]
                if repo_apps:
                    repo_groups.append(repo_apps)
            if repo_groups:
                ordered.extend(interleave(repo_groups))
        else:
            ordered.extend(data.get(key) or [])
    return ordered


def popular():
    settings = load_settings()
    enabled = settings["sources"]
    results = {}
    errors = []

    tasks = {}
    if enabled.get("core") or enabled.get("extra") or enabled.get("multilib"):
        tasks["official"] = official_popular
    if enabled.get("aur"):
        tasks["aur"] = aur_popular
    if enabled.get("flathub"):
        tasks["flathub"] = flathub_popular

    with ThreadPoolExecutor(max_workers=3) as pool:
        futures = {key: pool.submit(function) for key, function in tasks.items()}
        for key, future in futures.items():
            try:
                results[key] = future.result()
            except Exception as exc:
                errors.append(key + ": " + str(exc))
                results[key] = []
    return {"apps": ordered_priority_apps(results, settings), "errors": errors}


def search(query):
    text = str(query or "").strip()
    settings = load_settings()
    enabled = settings["sources"]
    results = {}
    errors = []

    def official():
        if not (enabled.get("core") or enabled.get("extra") or enabled.get("multilib")):
            return []
        return pacman_search(text)

    def aur():
        if not enabled.get("aur"):
            return []
        return aur_search(text, aur_mode(settings.get("aurHelper", "auto")))

    def flathub():
        if not enabled.get("flathub"):
            return []
        return flathub_search(text)

    with ThreadPoolExecutor(max_workers=3) as pool:
        futures = {
            "official": pool.submit(official),
            "aur": pool.submit(aur),
            "flathub": pool.submit(flathub),
        }
        for key in ("official", "aur", "flathub"):
            try:
                results[key] = futures[key].result()
            except Exception as exc:
                errors.append(key + " search failed: " + str(exc))
                results[key] = []
    return {"apps": ordered_priority_apps(results, settings), "errors": errors, "query": text}


def pacman_qi_all():
    result = run(["pacman", "-Qi"], timeout=60)
    if not result or result.returncode != 0:
        return []
    return parse_blocks(result.stdout)


def available_updates(aur=True):
    updates = {}
    result = run(["pacman", "-Qu"], timeout=20)
    if result and result.returncode == 0:
        for line in result.stdout.splitlines():
            match = re.match(r"^(\S+)\s+(\S+)\s+->\s+(\S+)", line.strip())
            if not match:
                continue
            name, current, newest = match.groups()
            state = pacman_state()
            source = "aur" if name in state["foreign"] else None
            if source:
                updates[key_for(source, name)] = {
                    "source": source, "id": name,
                    "current": current, "version": newest,
                }
            else:
                updates[key_for("pacman", name)] = {
                    "source": "pacman", "id": name,
                    "current": current, "version": newest,
                }

    if shutil.which("flatpak"):
        for scope in ("user", "system"):
            result = run([
                "flatpak", "remote-ls", "--updates", "--" + scope, "--app",
                "--columns=application,version",
            ], timeout=25)
            if not result or result.returncode != 0:
                continue
            for line in result.stdout.splitlines():
                fields = line.split("\t")
                if not fields or not fields[0].strip():
                    continue
                app_id = fields[0].strip()
                updates[key_for("flathub", app_id)] = {
                    "source": "flathub", "id": app_id,
                    "current": "", "version": fields[1].strip() if len(fields) > 1 else "",
                }

    if aur and shutil.which("yay"):
        result = run(["yay", "-Qua"], timeout=12)
        if result and result.returncode == 0:
            for line in result.stdout.splitlines():
                match = re.match(r"^(\S+)\s+(\S+)\s+->\s+(\S+)", line.strip())
                if not match:
                    continue
                name, current, newest = match.groups()
                updates[key_for("aur", name)] = {
                    "source": "aur", "id": name,
                    "current": current, "version": newest,
                }
    return updates


def installed_apps():
    state = pacman_state()
    repo_by_package = sync_repo_map()
    desktop_data = desktop_metadata()
    updates = available_updates(aur=True)
    apps = []

    for fields in pacman_qi_all():
        name = fields.get("Name", "")
        if not name:
            continue
        source = "aur" if name in state["foreign"] else repo_by_package.get(name, "local")
        version = fields.get("Version", "")
        desktop = app_from_desktop(name, desktop_data)
        explicit = "explicit" in fields.get("Install Reason", "").lower()
        update = updates.get(key_for("pacman", name)) or updates.get(key_for("aur", name))
        apps.append({
            "source": source,
            "repo": source if source in ALL_SOURCES else "local",
            "id": name,
            "name": (desktop or {}).get("name") or pretty_name(name),
            "summary": clean_text(fields.get("Description", ""), 240),
            "description": clean_text(fields.get("Description", ""), 2000),
            "version": version,
            "installedVersion": version,
            "installed": True,
            "installable": True,
            "protected": protected(name),
            "explicit": explicit,
            "removable": explicit and not protected(name),
            "arch": fields.get("Architecture", ""),
            "size": fields.get("Installed Size", ""),
            "maintainer": fields.get("Packager", ""),
            "url": fields.get("URL", ""),
            "licenses": fields.get("Licenses", ""),
            "icon": (desktop or {}).get("icon") or guess_icon_name(name),
            "iconUrl": "",
            "desktopFile": (desktop or {}).get("desktopFile", ""),
            "desktopId": (desktop or {}).get("desktopId", ""),
            "screenshots": [],
            "updateAvailable": bool(update),
            "updateVersion": update.get("version", "") if update else "",
            "popularity": 0,
            "votes": 0,
            "installs": 0,
            "isApp": desktop is not None,
        })

    _, flatpak_apps = flatpak_installed_all()
    for app in flatpak_apps:
        update = updates.get(key_for("flathub", app["id"]))
        app["updateAvailable"] = bool(update)
        app["updateVersion"] = update.get("version", "") if update else ""
        app["removable"] = True
        apps.append(app)

    apps.sort(key=lambda app: (not app.get("isApp"), app["source"], app["name"].lower()))
    return {"apps": apps, "updates": list(updates.values())}


# ---------------------------------------------------------------------------
# Detail
# ---------------------------------------------------------------------------

def info(source, ident, mode):
    source = str(source or "")
    ident = str(ident or "")
    if source in OFFICIAL_REPOS:
        return official_info(ident)
    if source == "aur":
        return aur_info(ident, mode)
    if source == "flathub":
        return flathub_info(ident)
    return None


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

AUTH_MODE = "polkit"
PASSWORD = ""
ASKPASS_FILE = ""
_SUDO_NOPASS = None
SHIM_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "shim")


def passwordless_sudo():
    global _SUDO_NOPASS
    if _SUDO_NOPASS is not None:
        return _SUDO_NOPASS
    if os.geteuid() == 0 or not shutil.which("sudo"):
        _SUDO_NOPASS = False
        return False
    result = run(["sudo", "-n", "true"], timeout=6)
    _SUDO_NOPASS = bool(result and result.returncode == 0)
    return _SUDO_NOPASS


def polkit_agent_running():
    result = run(["pgrep", "-f",
                  "hyprpolkitagent|qs -c polkit|polkit-gnome-authentication-agent|polkit-kde-authentication-agent"],
                 timeout=5)
    return bool(result and result.returncode == 0 and result.stdout.strip())


def privileged(command):
    if os.geteuid() == 0:
        return list(command)
    if AUTH_MODE == "password" and PASSWORD and shutil.which("sudo"):
        return ["sudo", "-A", "-p", ""] + list(command)
    if passwordless_sudo():
        return ["sudo", "-n"] + list(command)
    if shutil.which("pkexec") and polkit_agent_running():
        return ["pkexec"] + list(command)
    if shutil.which("pkexec"):
        return ["pkexec"] + list(command)
    if shutil.which("sudo"):
        return ["sudo", "-A", "-p", ""] + list(command)
    return list(command)


def prepare_askpass(password):
    global ASKPASS_FILE
    if not password:
        return {}
    try:
        fd, path = tempfile.mkstemp(prefix="cyan1de-store-askpass-", suffix=".txt")
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(password + "\n")
        ASKPASS_FILE = path
        script = os.path.abspath(ASKPASS_SCRIPT)
        if not os.path.isfile(script):
            return {}
        os.chmod(script, 0o755)
        return {
            "CYAN1DE_STORE_ASKPASS_FILE": path,
            "SUDO_ASKPASS": script,
            "SUDO_ASKPASS_REQUIRE": "force",
        }
    except Exception:
        return {}


def cleanup_askpass():
    if ASKPASS_FILE:
        try:
            os.unlink(ASKPASS_FILE)
        except OSError:
            pass


def aur_env(action_env):
    """Environment for makepkg and AUR helpers, which run sudo on their own."""
    if action_env or os.geteuid() == 0 or passwordless_sudo() or not shutil.which("pkexec"):
        return action_env
    os.chmod(os.path.join(SHIM_DIR, "sudo"), 0o755)
    return {"PATH": os.path.abspath(SHIM_DIR) + os.pathsep + os.environ.get("PATH", os.defpath)}


# Piped pacman prints no percentages, so its phase headings mark the progress.
PACMAN_PHASES = (
    (":: Retrieving packages", 10),
    ("checking keyring", 40),
    ("checking package integrity", 50),
    ("loading package files", 60),
    ("checking for file conflicts", 65),
    (":: Processing package changes", 70),
    (":: Running post-transaction hooks", 80),
)


def line_progress(text, last):
    for heading, value in PACMAN_PHASES:
        if text.startswith(heading):
            return value
    fraction = re.match(r"\s*\((\d+)\s*/\s*(\d+)\)", text)
    if fraction:
        done = int(fraction.group(1)) / max(1, int(fraction.group(2)))
        # Hook counters run after the packages are already in place.
        return int(80 + 19 * done) if last >= 80 else int(100 * done)
    percent = re.search(r"(\d{1,3})\s*%", text)
    return int(percent.group(1)) if percent else None


def run_stream(command, intro, action_env=None, cwd=None):
    emit({"type": "log", "text": intro})
    environment = dict(os.environ)
    environment.update(action_env or {})
    environment.setdefault("LC_ALL", "C")
    environment.setdefault("GIT_TERMINAL_PROMPT", "0")
    try:
        process = subprocess.Popen(
            command,
            cwd=cwd,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            stdin=subprocess.DEVNULL,
            text=True,
            bufsize=1,
            errors="replace",
            env=environment,
        )
    except FileNotFoundError:
        emit({"type": "log", "text": "Command not found: " + str(command[0])})
        return 127, "Command not found"
    except Exception as exc:
        emit({"type": "log", "text": "Could not start " + str(command[0]) + ": " + str(exc)})
        return 126, str(exc)

    last_progress = 0
    try:
        if process.stdout is not None:
            for line in process.stdout:
                text = ANSI_RE.sub("", line.rstrip("\n"))
                emit({"type": "log", "text": text})
                progress = line_progress(text, last_progress)
                if progress is not None:
                    progress = max(0, min(99, progress))
                    # Never move backwards: each phase restarts its own count.
                    if progress > last_progress:
                        last_progress = progress
                        emit({"type": "progress", "value": progress})
        code = process.wait()
    except Exception as exc:
        try:
            process.kill()
        except Exception:
            pass
        emit({"type": "log", "text": "Operation interrupted: " + str(exc)})
        return 130, str(exc)
    return code, ""


def stream(command, intro, action_env=None):
    code, _ = run_stream(command, intro, action_env)
    emit({"type": "done", "ok": code == 0, "code": code})
    return code


def aur_helper_command(helper, package, action="install"):
    base = [helper]
    if action == "install":
        base += ["-S", "--needed", "--noconfirm", "--sudoloop",
                 "--answerclean", "None", "--answerdiff", "None",
                 "--answeredit", "None", "--answerupgrade", "None"]
    else:
        base += ["-S", "--needed", "--noconfirm"]
    return base + [package]


def install_makepkg(package, action_env):
    os.makedirs(AUR_CACHE, exist_ok=True)
    destination = os.path.join(AUR_CACHE, safe_key(package))
    shutil.rmtree(destination, ignore_errors=True)
    intro = "Cloning " + package + " from the AUR…"
    code, _ = run_stream(
        ["git", "clone", "--depth", "1",
         "https://aur.archlinux.org/" + package + ".git", destination],
        intro)
    if code == 0:
        code, _ = run_stream(
            ["makepkg", "-si", "--noconfirm"],
            "Building and installing " + package + "…", aur_env(action_env), cwd=destination)
    shutil.rmtree(destination, ignore_errors=True)
    emit({"type": "done", "ok": code == 0, "code": code})
    return code


def resolve_best_source(package, settings=None):
    """Pick the first enabled source in priority order that serves package."""
    data = settings if isinstance(settings, dict) else load_settings()
    enabled = data.get("sources") or {}
    repo_map = sync_repo_map()
    for group in priority_order(data):
        if group == "official":
            if not any(enabled.get(repo, True) for repo in OFFICIAL_REPOS):
                continue
            repo = repo_map.get(package)
            if repo in OFFICIAL_REPOS and enabled.get(repo, True):
                return repo
        elif group == "aur":
            if not enabled.get("aur"):
                continue
            if aur_rpc_info([package]):
                return "aur"
        elif group == "flathub":
            if not enabled.get("flathub") or not shutil.which("flatpak"):
                continue
            hit = flathub_lookup(package)
            if hit and str(hit.get("app_id", "")) == package:
                return "flathub"
    return ""


def action_install(source, package):
    settings = load_settings()
    if source in ("", "auto", "best"):
        source = resolve_best_source(package, settings)
        if not source:
            emit({"type": "log", "text":
                  "Could not resolve an enabled source for " + package + "."})
            emit({"type": "done", "ok": False, "code": 2})
            return 2
    action_env = prepare_askpass(PASSWORD)
    try:
        if source in OFFICIAL_REPOS:
            return stream(
                privileged(["pacman", "-S", "--needed", "--noconfirm", package]),
                "Installing " + package + " from " + source + "…", action_env)
        if source == "aur":
            mode = aur_mode(settings.get("aurHelper", "auto"))
            if not mode:
                emit({"type": "log", "text":
                      "No AUR helper or makepkg setup found. Install yay/paru, "
                      "or install base-devel + git for the makepkg fallback."})
                emit({"type": "done", "ok": False, "code": 127})
                return 127
            if mode == "makepkg":
                return install_makepkg(package, action_env)
            return stream(
                aur_helper_command(mode, package),
                "Installing " + package + " from the AUR via " + mode + "…",
                aur_env(action_env))
        if source == "flathub":
            if not shutil.which("flatpak"):
                emit({"type": "log", "text": "Flatpak is not installed."})
                emit({"type": "done", "ok": False, "code": 127})
                return 127
            scope = settings.get("flatpakScope", "user")
            remote = settings.get("flatpakRemote", "flathub")
            if not ensure_flatpak_remote(remote, scope, action_env, PASSWORD):
                emit({"type": "log", "text":
                      "Could not add the " + remote + " remote for " + scope + " scope."})
                emit({"type": "done", "ok": False, "code": 1})
                return 1
            command = ["flatpak", "install", "--" + scope, "--noninteractive",
                       "-y", remote, package]
            if scope == "system":
                command = privileged(command)
            return stream(command,
                          "Installing " + package + " from Flathub (" + scope + " scope)…",
                          action_env)
        emit({"type": "done", "ok": False, "code": 2})
        return 2
    finally:
        cleanup_askpass()


def action_remove(source, package):
    settings = load_settings()
    if protected(package):
        emit({"type": "log", "text": package + " is required by cyan1de. It is protected."})
        emit({"type": "done", "ok": False, "code": 1})
        return 1
    action_env = prepare_askpass(PASSWORD)
    try:
        if source in OFFICIAL_REPOS:
            return stream(
                privileged(["pacman", "-Rns", "--noconfirm", package]),
                "Removing " + package + "…", action_env)
        if source == "aur":
            return stream(
                privileged(["pacman", "-Rns", "--noconfirm", package]),
                "Removing " + package + "…", action_env)
        if source == "flathub":
            if not shutil.which("flatpak"):
                emit({"type": "done", "ok": False, "code": 127})
                return 127
            scope = flatpak_scope_for(package) or settings.get("flatpakScope", "user")
            command = ["flatpak", "uninstall", "--" + scope, "-y", package]
            if scope == "system":
                command = privileged(command)
            return stream(command, "Removing " + package + " (" + scope + " scope)…",
                          action_env)
        emit({"type": "done", "ok": False, "code": 2})
        return 2
    finally:
        cleanup_askpass()


def action_update(source, package):
    settings = load_settings()
    action_env = prepare_askpass(PASSWORD)
    try:
        if source in OFFICIAL_REPOS:
            return stream(
                privileged(["pacman", "-S", "--needed", "--noconfirm", package]),
                "Updating " + package + "…", action_env)
        if source == "aur":
            mode = aur_mode(settings.get("aurHelper", "auto"))
            if not mode:
                emit({"type": "done", "ok": False, "code": 127})
                return 127
            if mode == "makepkg":
                return install_makepkg(package, action_env)
            return stream(
                aur_helper_command(mode, package, "update"),
                "Updating " + package + " from the AUR via " + mode + "…",
                aur_env(action_env))
        if source == "flathub":
            if not shutil.which("flatpak"):
                emit({"type": "done", "ok": False, "code": 127})
                return 127
            scope = flatpak_scope_for(package) or settings.get("flatpakScope", "user")
            command = ["flatpak", "update", "--" + scope, "--noninteractive", "-y", package]
            if scope == "system":
                command = privileged(command)
            return stream(command, "Updating " + package + "…", action_env)
        emit({"type": "done", "ok": False, "code": 2})
        return 2
    finally:
        cleanup_askpass()


def action_refresh(source):
    settings = load_settings()
    action_env = prepare_askpass(PASSWORD)
    try:
        if source in OFFICIAL_REPOS or source == "pacman":
            return stream(
                privileged(["pacman", "-Sy"]),
                "Refreshing the pacman databases…", action_env)
        if source in ("flathub", "flatpak"):
            if not shutil.which("flatpak"):
                emit({"type": "done", "ok": False, "code": 127})
                return 127
            scope = settings.get("flatpakScope", "user")
            remote = settings.get("flatpakRemote", "flathub")
            ensure_flatpak_remote(remote, scope, action_env, PASSWORD)
            command = ["flatpak", "update", "--appstream", "--" + scope]
            if scope == "system":
                command = privileged(command)
            return stream(command,
                          "Refreshing Flatpak appstream (" + scope + " scope)…",
                          action_env)
        if source == "aur":
            emit({"type": "log", "text": "The AUR has no local database to refresh."})
            emit({"type": "done", "ok": True, "code": 0})
            return 0
        emit({"type": "done", "ok": False, "code": 2})
        return 2
    finally:
        cleanup_askpass()


def add_flathub():
    settings = load_settings()
    action_env = prepare_askpass(PASSWORD)
    try:
        scope = settings.get("flatpakScope", "user")
        remote = settings.get("flatpakRemote", "flathub")
        if not shutil.which("flatpak"):
            emit({"type": "log", "text": "Flatpak is not installed."})
            emit({"type": "done", "ok": False, "code": 127})
            return 127
        if ensure_flatpak_remote(remote, scope, action_env, PASSWORD):
            emit({"type": "log", "text": remote + " is available for " + scope + " scope."})
            emit({"type": "done", "ok": True, "code": 0})
            return 0
        emit({"type": "log", "text": "Could not add " + remote + "."})
        emit({"type": "done", "ok": False, "code": 1})
        return 1
    finally:
        cleanup_askpass()


# ---------------------------------------------------------------------------
# Detection
# ---------------------------------------------------------------------------

def aur_health():
    cache_path = _cache_path(os.path.join(HTTP_CACHE, "health"), "aur")
    cached = read_cache(cache_path, 180)
    if cached is not None:
        return bool(cached)
    data = http_json(AUR_RPC + "/info?arg[]=yay", timeout=3)
    ok = bool(isinstance(data, dict) and data.get("resultcount", 0) > 0)
    write_cache(cache_path, ok)
    return ok


def detect():
    settings = load_settings()
    repos = repo_statuses(counts=True)
    mode = aur_mode(settings.get("aurHelper", "auto"))
    online = aur_health() if settings["sources"].get("aur") else False
    flatpak_binary = flatpak_version()
    remotes = flatpak_remotes()
    flatpak_scopes = sorted({item["scope"] for item in remotes})
    tools = {
        "pacman": shutil.which("pacman") or "",
        "vercmp": shutil.which("vercmp") or "",
        "aurHelper": detect_aur_helper(settings.get("aurHelper", "auto")),
        "aurMode": mode,
        "aurOnline": online,
        "yay": shutil.which("yay") or "",
        "paru": shutil.which("paru") or "",
        "makepkg": shutil.which("makepkg") or "",
        "git": shutil.which("git") or "",
        "flatpak": flatpak_binary,
        "flatpakBin": shutil.which("flatpak") or "",
        "flatpakScopes": flatpak_scopes,
        "flatpakRemotes": remotes,
        "pkexec": shutil.which("pkexec") or "",
        "sudo": shutil.which("sudo") or "",
        "polkit": bool(shutil.which("pkexec")),
        "polkitAgent": polkit_agent_running(),
        "sudoPasswordless": passwordless_sudo(),
        "authModes": {
            "polkit": bool(shutil.which("pkexec")),
            "password": bool(shutil.which("sudo")),
        },
    }
    return {
        "settings": settings,
        "repos": repos,
        "tools": tools,
        "cache": CACHE_ROOT,
        "cacheDir": CACHE_ROOT,
    }


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------

def read_password():
    try:
        line = sys.stdin.readline()
    except Exception:
        line = ""
    return line.rstrip("\r\n")


def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("popular")
    sub.add_parser("installed")
    sub.add_parser("updates")
    sub.add_parser("detect")
    sub.add_parser("get-settings")
    sub.add_parser("add-flathub")
    sub.add_parser("cache-icons")

    search_parser = sub.add_parser("search")
    search_parser.add_argument("query")

    info_parser = sub.add_parser("info")
    info_parser.add_argument("source")
    info_parser.add_argument("package")

    install_parser = sub.add_parser("install")
    install_parser.add_argument("source")
    install_parser.add_argument("package")

    remove_parser = sub.add_parser("remove")
    remove_parser.add_argument("source")
    remove_parser.add_argument("package")

    update_parser = sub.add_parser("update")
    update_parser.add_argument("source")
    update_parser.add_argument("package")

    refresh_parser = sub.add_parser("refresh")
    refresh_parser.add_argument("source")

    save_parser = sub.add_parser("save-settings")
    save_parser.add_argument("payload")

    args = parser.parse_args()

    global AUTH_MODE, PASSWORD
    action_commands = {"install", "remove", "update", "refresh", "add-flathub"}
    requested_auth = os.environ.get("CYAN1DE_STORE_AUTH", "").strip().lower()
    if args.command in action_commands:
        if requested_auth in ("polkit", "password"):
            AUTH_MODE = requested_auth
        elif load_settings().get("privilege") == "password":
            AUTH_MODE = "password"
        if AUTH_MODE == "password":
            PASSWORD = read_password()

    os.makedirs(ICON_CACHE, exist_ok=True)
    os.makedirs(SHOT_CACHE, exist_ok=True)
    os.makedirs(HTTP_CACHE, exist_ok=True)

    try:
        if args.command == "popular":
            emit(popular())
        elif args.command == "search":
            emit(search(args.query))
        elif args.command == "installed":
            emit(installed_apps())
        elif args.command == "updates":
            emit({"updates": list(available_updates(aur=True).values())})
        elif args.command == "info":
            mode = aur_mode(load_settings().get("aurHelper", "auto"))
            record = info(args.source, args.package, mode)
            if record:
                emit(record)
            else:
                emit({"error": "No details found for " + args.source + "/" + args.package})
        elif args.command == "detect":
            emit(detect())
        elif args.command == "get-settings":
            emit(load_settings())
        elif args.command == "save-settings":
            try:
                emit(save_settings(json.loads(args.payload)))
            except Exception as exc:
                fail(exc)
        elif args.command == "cache-icons":
            try:
                payload = json.loads(read_password() or "{}")
            except Exception:
                payload = {}
            items = payload.get("items", []) if isinstance(payload, dict) else []
            emit({"icons": icon_cache_payload(items)})
        elif args.command == "install":
            action_install(args.source, validate_name(args.package))
        elif args.command == "remove":
            action_remove(args.source, validate_name(args.package))
        elif args.command == "update":
            action_update(args.source, validate_name(args.package))
        elif args.command == "refresh":
            action_refresh(args.source)
        elif args.command == "add-flathub":
            add_flathub()
        return 0
    except ValueError as exc:
        return fail(exc)
    except Exception as exc:
        return fail(exc)


if __name__ == "__main__":
    sys.exit(main())
