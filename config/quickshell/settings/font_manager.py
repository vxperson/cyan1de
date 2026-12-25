#!/usr/bin/env python3
"""cyan1de font manager.

Commands print a single JSON object on stdout so the Quickshell Settings app can
consume the results from an asynchronous Process:

  list                       installed font families + Google Sans status
  validate <path>            validate and install a dropped/browsed .ttf/.otf
  provision-google-sans      find/install Google Sans, or report a fallback
  apply <family>             apply a family across Quickshell-adjacent apps
"""

import configparser
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile
from pathlib import Path

HOME = Path.home()
CONFIG = HOME / ".config"
CUSTOM_FONT_DIR = HOME / ".local" / "share" / "fonts" / "cyan1de-custom"
FONTCONFIG_FILE = CONFIG / "fontconfig" / "conf.d" / "99-cyan1de-font.conf"
GTK_FILES = [
    CONFIG / "gtk-3.0" / "settings.ini",
    CONFIG / "gtk-4.0" / "settings.ini",
]
QT6CT_FILE = CONFIG / "qt6ct" / "qt6ct.conf"
ALACRITTY_DIR = CONFIG / "alacritty"
FIREFOX_DIRS = [
    HOME / ".config" / "mozilla" / "firefox",
    HOME / ".mozilla" / "firefox",
    HOME / ".var" / "app" / "org.mozilla.firefox" / ".mozilla" / "firefox",
    HOME / "snap" / "firefox" / "common" / ".mozilla" / "firefox",
]
DEFAULT_FONT = "JetBrainsMono Nerd Font"
NERD_FALLBACK = "JetBrainsMono Nerd Font"
NERD_MONO = "JetBrainsMono Nerd Font Mono"
EMOJI_FALLBACK = "Noto Color Emoji"
M3_FALLBACKS = ("Noto Sans", "Adwaita Sans", "Carlito", "DejaVu Sans")


def run(cmd, timeout=20, stdin_data=None):
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout,
                              input=stdin_data)
        return proc.returncode, proc.stdout or "", proc.stderr or ""
    except FileNotFoundError:
        return 127, "", "command not found: " + str(cmd[0])
    except subprocess.TimeoutExpired:
        return 124, "", "timed out: " + " ".join(cmd)
    except Exception as exc:  # pragma: no cover - defensive
        return 1, "", str(exc)


def emit(payload, code=0):
    json.dump(payload, sys.stdout, ensure_ascii=False)
    sys.stdout.write("\n")
    sys.stdout.flush()
    sys.exit(code)


def families_raw():
    code, out, _ = run(["fc-list", "--format", "%{family}\\n"], timeout=15)
    if code != 0:
        return []
    result = []
    seen = set()
    for line in out.splitlines():
        for part in line.split(","):
            name = part.strip()
            if not name or name in seen:
                continue
            # Ignore style-only suffixes accidentally exposed as families.
            if name.startswith("."):
                continue
            seen.add(name)
            result.append(name)
    result.sort(key=lambda s: s.lower())
    return result


def google_sans_family(families=None):
    fams = families if families is not None else families_raw()
    exact = [f for f in fams if f.strip().lower() == "google sans"]
    if exact:
        return exact[0]
    for candidate in ("Google Sans Flex", "Product Sans", "Google Sans Text"):
        for f in fams:
            if f.strip().lower() == candidate.lower():
                return f
    scored = []
    for f in fams:
        low = f.lower()
        if "google sans" in low or "googlesans" in low or "product sans" in low:
            score = 0
            if low.startswith("google sans"):
                score += 2
            if "code" in low or "mono" in low:
                score -= 2
            if "symbol" in low:
                score -= 1
            scored.append((score, -len(f), f))
    if scored:
        scored.sort(reverse=True)
        return scored[0][2]
    return ""


def best_m3_fallback(families=None):
    fams = families if families is not None else families_raw()
    for candidate in M3_FALLBACKS:
        for f in fams:
            if f.strip().lower() == candidate.lower():
                return f
    for f in fams:
        if "sans" in f.lower() and "mono" not in f.lower():
            return f
    return DEFAULT_FONT


def font_spacing(family):
    """Return fontconfig spacing flags for the first exact family match."""
    code, out, _ = run(["fc-list", "--format", "%{family}\\t%{spacing}\\n"],
                       timeout=15)
    if code != 0:
        return None
    wanted = family.strip().lower()
    for line in out.splitlines():
        if "\t" not in line:
            continue
        names, spacing = line.split("\t", 1)
        parts = [p.strip().lower() for p in names.split(",")]
        if wanted not in parts:
            continue
        try:
            value = int(spacing.strip().split()[0])
            return value
        except (ValueError, IndexError):
            return None
    return None


def is_monospace(family):
    spacing = font_spacing(family)
    if spacing is not None:
        # Fontconfig: 100 = mono, 110 = dual width (also monospace-friendly).
        return spacing in (100, 110)
    low = family.lower()
    return any(token in low for token in
               ("mono", "code", "fixed", "console", "terminus", "iosevka"))


def read_text(path):
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except FileNotFoundError:
        return ""
    except Exception:
        return ""


def backup_once(path):
    if not path.exists():
        return
    backup = path.with_name(path.name + ".bak.cyan1de")
    if not backup.exists():
        try:
            shutil.copy2(path, backup)
        except Exception:
            pass


def write_text(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=path.name + ".", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(text)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def replace_block(text, begin, end, block):
    pattern = re.compile(re.escape(begin) + r".*?" + re.escape(end) + r"\n?", re.S)
    if pattern.search(text):
        new_text = pattern.sub(block, text, count=1)
    else:
        if text and not text.endswith("\n"):
            text += "\n"
        if text and not text.endswith("\n\n") and block.startswith("\n"):
            pass
        new_text = text + ("\n" if text and not text.endswith("\n\n") else "") + block
    return new_text


def fc_cache():
    if shutil.which("fc-cache"):
        run(["fc-cache", "-f"], timeout=40)


# ---------------------------------------------------------------------------
# Commands
# ---------------------------------------------------------------------------

def cmd_list():
    fams = families_raw()
    google = google_sans_family(fams)
    emit({
        "ok": True,
        "families": fams,
        "googleSans": google,
        "googleSansAvailable": bool(google),
        "fallbackM3": best_m3_fallback(fams),
        "presetDefault": DEFAULT_FONT,
        "presetM3": google or "Google Sans",
        "customFontDir": str(CUSTOM_FONT_DIR),
    })


def valid_font_file(path):
    try:
        size = path.stat().st_size
        with path.open("rb") as handle:
            magic = handle.read(4)
    except Exception as exc:
        return False, "Cannot read file: " + str(exc)
    if size < 64:
        return False, "File is too small to be a font"
    if magic in (b"\x00\x01\x00\x00", b"true", b"ttcf"):
        return True, "TrueType"
    if magic == b"OTTO":
        return True, "OpenType"
    return False, "Unrecognised font header (expected TrueType or OpenType)"


def safe_filename(name):
    base = os.path.basename(name)
    base = re.sub(r"[^A-Za-z0-9._-]+", "-", base).strip("-")
    if not base:
        base = "font.ttf"
    lower = base.lower()
    if not (lower.endswith(".ttf") or lower.endswith(".otf")):
        base += ".ttf"
    return base


def install_font_file(source):
    source = Path(source).expanduser()
    if not source.is_file():
        return None, "Font file does not exist"
    ext = source.suffix.lower()
    if ext not in (".ttf", ".otf", ".ttc"):
        return None, "Only .ttf and .otf font files can be imported"
    ok, reason = valid_font_file(source)
    if not ok:
        return None, reason

    code, out, err = run(["fc-scan", "--format", "%{family}\\n", str(source)],
                         timeout=15)
    if code != 0:
        return None, "fc-scan rejected the font: " + (err.strip() or "invalid font")
    families = []
    for line in out.splitlines():
        for part in line.split(","):
            name = part.strip()
            if name:
                families.append(name)
    if not families:
        return None, "The font does not declare a family name"

    CUSTOM_FONT_DIR.mkdir(parents=True, exist_ok=True)
    target = CUSTOM_FONT_DIR / safe_filename(source.name)
    counter = 1
    while target.exists() and target.read_bytes() != source.read_bytes():
        stem = Path(safe_filename(source.name)).stem
        suffix = Path(safe_filename(source.name)).suffix
        target = CUSTOM_FONT_DIR / (stem + "-" + str(counter) + suffix)
        counter += 1
    if not target.exists():
        shutil.copy2(source, target)
    fc_cache()
    emitted = families[0]
    return {
        "family": emitted,
        "families": families,
        "path": str(target),
        "installed": True,
    }, ""


def cmd_validate(path):
    if not path:
        emit({"ok": False, "error": "No font file path was provided"}, 1)
    info, err = install_font_file(path)
    if err:
        emit({"ok": False, "error": err}, 1)
    emit({
        "ok": True,
        "family": info["family"],
        "families": info["families"],
        "path": info["path"],
        "message": "Installed " + info["family"],
    })


def find_local_google_sans_files():
    roots = [
        HOME / ".local" / "share" / "fonts",
        HOME / ".fonts",
        HOME / ".cache" / "cyan1de" / "fonts",
        HOME / "Downloads",
        Path(__file__).resolve().parent / "fonts",
        Path(__file__).resolve().parent.parent / "shared" / "fonts",
    ]
    matches = []
    pattern = re.compile(r"(google.?sans|product.?sans)", re.I)
    for root in roots:
        if not root.is_dir():
            continue
        try:
            for base, _dirs, files in os.walk(root):
                for name in files:
                    if not name.lower().endswith((".ttf", ".otf", ".ttc")):
                        continue
                    if pattern.search(name):
                        matches.append(Path(base) / name)
        except Exception:
            continue
    return matches


def install_google_sans_archives():
    """Install Google Sans from a previously downloaded archive in caches."""
    archive_roots = [
        HOME / ".cache" / "yay",
        HOME / ".cache" / "cyan1de" / "fonts",
        HOME / "Downloads",
    ]
    installed = []
    seen = set()
    for root in archive_roots:
        if not root.is_dir():
            continue
        try:
            candidates = list(root.rglob("*Google*Sans*.zip"))
        except Exception:
            continue
        for archive in candidates:
            if archive in seen:
                continue
            seen.add(archive)
            try:
                with zipfile.ZipFile(str(archive)) as zf:
                    members = []
                    seen_bases = set()
                    for name in zf.namelist():
                        base = os.path.basename(name)
                        if ("/build/GoogleSans/static/" not in "/" + name
                                and "/static/" not in "/" + name):
                            continue
                        if not base.startswith("GoogleSans-"):
                            continue
                        if not name.lower().endswith(".ttf"):
                            continue
                        if base in seen_bases:
                            continue
                        seen_bases.add(base)
                        members.append(name)
                    if not members:
                        # Fallback to non-static TTF files in the archive.
                        members = [
                            name for name in zf.namelist()
                            if "GoogleSans" in os.path.basename(name)
                            and not os.path.basename(name).startswith("GoogleSansText")
                            and not os.path.basename(name).startswith("GoogleSansItalic")
                            and name.lower().endswith(".ttf")
                        ][:6]
                    with tempfile.TemporaryDirectory(prefix="cyan1de-gs-") as tmp:
                        for name in members:
                            base = os.path.basename(name)
                            target = Path(tmp) / base
                            with zf.open(name) as src, open(target, "wb") as dst:
                                shutil.copyfileobj(src, dst)
                            info, _err = install_font_file(target)
                            if info:
                                installed.append(info["family"])
            except Exception:
                continue
    return installed


def cmd_provision_google_sans():
    fams = families_raw()
    google = google_sans_family(fams)
    if google:
        emit({
            "ok": True,
            "family": google,
            "source": "installed",
            "message": google + " is already installed",
        })

    # 1. Local caches / assets / Downloads.
    local_files = find_local_google_sans_files()
    installed_families = []
    for file in local_files:
        info, _err = install_font_file(file)
        if info:
            installed_families.extend(info["families"])
    if not installed_families:
        installed_families = install_google_sans_archives()
    if installed_families:
        fc_cache()
        fams = families_raw()
        google = google_sans_family(fams)
        if google:
            emit({
                "ok": True,
                "family": google,
                "source": "local",
                "message": "Installed " + google + " from a local cache",
            })

    # 2. Non-interactive AUR provisioning when a helper and passwordless sudo
    # are configured. The Quickshell process stays responsive while this runs.
    helper = shutil.which("yay") or shutil.which("paru")
    can_sudo = False
    if shutil.which("sudo") and os.geteuid() != 0:
        code, _out, _err = run(["sudo", "-n", "true"], timeout=6)
        can_sudo = code == 0
    elif os.geteuid() == 0:
        can_sudo = True

    if helper and can_sudo:
        packages = ["ttf-google-sans-hinted"]
        env = os.environ.copy()
        env["SUDO_ASKPASS"] = "/bin/false"
        env.pop("SUDO_ASKPASS_REQUIRE", None)
        installed = False
        try:
            proc = subprocess.run(
                [helper, "-S", "--noconfirm", "--needed"] + packages,
                capture_output=True, text=True, timeout=180,
                stdin=subprocess.DEVNULL, env=env)
            installed = proc.returncode == 0
        except Exception:
            installed = False
        if installed:
            fc_cache()
            fams = families_raw()
            google = google_sans_family(fams)
            if google:
                emit({
                    "ok": True,
                    "family": google,
                    "source": "aur",
                    "message": "Installed " + google + " from the AUR",
                })

    # A failed helper build can still leave the source archive in its cache.
    if install_google_sans_archives():
        fc_cache()
        fams = families_raw()
        google = google_sans_family(fams)
        if google:
            emit({
                "ok": True,
                "family": google,
                "source": "cache",
                "message": "Installed " + google + " from a downloaded archive",
            })

    fams = families_raw()
    fallback = best_m3_fallback(fams)
    emit({
        "ok": False,
        "family": "",
        "fallback": fallback,
        "available": False,
        "message": "Google Sans is unavailable; using " + fallback
            + " until it is installed or dropped into the Font Switcher",
    })


# ---------------------------------------------------------------------------
# System-wide appliers
# ---------------------------------------------------------------------------

def apply_fontconfig(family, mono_family):
    # User conf.d files are loaded early through 50-user.conf, before the
    # system 60-latin/66-noto generic-family aliases. Plain <alias><prefer>
    # blocks therefore lose to those later rules. Explicit pattern matches with
    # strong prepend bindings win regardless of load order, so generic families
    # (sans-serif, system-ui, serif, monospace) actually resolve to the chosen
    # font for Firefox, Chromium/Electron, GTK, Qt and other fontconfig apps.
    def generic_match(name, target):
        return f'''  <match target="pattern">
    <test name="family" qual="any"><string>{name}</string></test>
    <edit name="family" mode="prepend" binding="strong"><string>{xml_escape(target)}</string></edit>
  </match>'''
    rules = []
    for generic in ("sans-serif", "serif", "system-ui",
                    "ui-sans-serif", "ui-serif"):
        rules.append(generic_match(generic, family))
    for generic in ("monospace", "ui-monospace"):
        rules.append(generic_match(generic, mono_family))
    fallbacks = []
    for fallback in (NERD_FALLBACK, EMOJI_FALLBACK):
        if fallback not in fallbacks and fallback != family and fallback != mono_family:
            fallbacks.append(fallback)
    fallback_xml = "".join(f"<string>{xml_escape(f)}</string>" for f in fallbacks)
    rules.append(f'''  <match target="pattern">
    <test name="family" qual="any"><string>{xml_escape(family)}</string></test>
    <edit name="family" mode="append_last" binding="weak">{fallback_xml}</edit>
  </match>''')
    content = f'''<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig>
  <!-- # BEGIN cyan1de FONT -->
{chr(10).join(rules)}
  <!-- # END cyan1de FONT -->
</fontconfig>
'''
    backup_once(FONTCONFIG_FILE)
    write_text(FONTCONFIG_FILE, content)
    return str(FONTCONFIG_FILE)


def xml_escape(text):
    return (text.replace("&", "&amp;").replace("<", "&lt;")
            .replace(">", "&gt;").replace('"', "&quot;"))


def update_ini_font(path, key, value, section="Settings"):
    text = read_text(path)
    backup_once(path)
    lines = text.splitlines()
    out = []
    in_section = False
    saw_section = False
    wrote = False
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if in_section and not wrote:
                out.append(key + "=" + value)
                wrote = True
            in_section = stripped[1:-1].strip() == section
            if in_section:
                saw_section = True
            out.append(line)
            continue
        if in_section and re.match(r"^\s*" + re.escape(key) + r"\s*=", line):
            if not wrote:
                out.append(key + "=" + value)
                wrote = True
            continue
        out.append(line)
    if not saw_section:
        if out and out[-1].strip() != "":
            out.append("")
        out.append("[" + section + "]")
        out.append(key + "=" + value)
    elif not wrote:
        # Insert immediately after the section header.
        for idx, line in enumerate(out):
            if line.strip() == "[" + section + "]":
                out.insert(idx + 1, key + "=" + value)
                break
    new_text = "\n".join(out).rstrip("\n") + "\n"
    write_text(path, new_text)
    return str(path)


def apply_gtk(family):
    applied = []
    for path in GTK_FILES:
        try:
            # GTK expects Pango font syntax; use size 10 as a clean default.
            update_ini_font(path, "gtk-font-name", family + " 10")
            applied.append(str(path))
        except Exception:
            pass
    return applied


def apply_qt6ct(family):
    text = read_text(QT6CT_FILE)
    backup_once(QT6CT_FILE)
    value = '"' + family + ',10,-1,5,50,0,0,0,0,0"'
    if not text.strip():
        text = "[Appearance]\nfont=" + value + "\n"
    else:
        lines = text.splitlines()
        out = []
        in_appearance = False
        saw_appearance = False
        wrote = False
        for line in lines:
            stripped = line.strip()
            if stripped.startswith("[") and stripped.endswith("]"):
                if in_appearance and not wrote:
                    out.append("font=" + value)
                    wrote = True
                in_appearance = stripped[1:-1].strip() == "Appearance"
                if in_appearance:
                    saw_appearance = True
                out.append(line)
                continue
            if in_appearance and re.match(r"^\s*font\s*=", line):
                if not wrote:
                    out.append("font=" + value)
                    wrote = True
                continue
            out.append(line)
        if not saw_appearance:
            if out and out[-1].strip() != "":
                out.append("")
            out.append("[Appearance]")
            out.append("font=" + value)
        elif not wrote:
            for idx, line in enumerate(out):
                if line.strip() == "[Appearance]":
                    out.insert(idx + 1, "font=" + value)
                    break
        text = "\n".join(out).rstrip("\n") + "\n"
    write_text(QT6CT_FILE, text)
    return str(QT6CT_FILE)


def update_toml_family(text, family):
    """Update font family keys while preserving every other Alacritty setting."""
    lines = text.splitlines()
    current = ""
    changed = False
    out = []
    section_has_font = False

    def family_replacement(line):
        return re.sub(r'(family\s*=\s*")([^"]*)(")',
                      lambda m: m.group(1) + family + m.group(3), line, count=1)

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if current == "font" and not section_has_font:
                out.append('normal = { family = "' + family + '", style = "Regular" }')
            current = stripped.strip("[]").strip()
            section_has_font = False
            out.append(line)
            continue
        if current == "font" or current.startswith("font."):
            if re.search(r'\bfamily\s*=\s*"', line):
                new_line = family_replacement(line)
                if new_line != line:
                    changed = True
                section_has_font = True
                out.append(new_line)
                continue
            if re.match(r"^\s*(normal|bold|italic)\s*=", line):
                if "family" in line:
                    section_has_font = True
                out.append(line)
                continue
        out.append(line)
    if current == "font" and not section_has_font:
        out.append('normal = { family = "' + family + '", style = "Regular" }')
        changed = True
    if "font" not in [ln.strip().strip("[]").strip() for ln in lines
                      if ln.strip().startswith("[")] and not changed:
        if out and out[-1].strip() != "":
            out.append("")
        out.append("[font]")
        out.append('normal = { family = "' + family + '", style = "Regular" }')
        out.append('bold = { family = "' + family + '", style = "Bold" }')
        out.append('italic = { family = "' + family + '", style = "Italic" }')
        changed = True
    return "\n".join(out).rstrip("\n") + "\n", changed


def apply_alacritty(family, mono_family):
    # The terminal needs a monospace face. If the chosen UI font is
    # proportional, keep Alacritty on a clean monospace fallback while the
    # Font Switcher reports the pairing.
    terminal_family = family if is_monospace(family) else mono_family
    toml_path = ALACRITTY_DIR / "alacritty.toml"
    yml_path = ALACRITTY_DIR / "alacritty.yml"
    json_path = ALACRITTY_DIR / "alacritty.json"
    if toml_path.exists() or (not yml_path.exists() and not json_path.exists()):
        text = read_text(toml_path)
        if not text.strip():
            text = ('[font]\n'
                    'normal = { family = "' + terminal_family + '", style = "Regular" }\n'
                    'bold = { family = "' + terminal_family + '", style = "Bold" }\n'
                    'italic = { family = "' + terminal_family + '", style = "Italic" }\n'
                    '[window]\n')
        backup_once(toml_path)
        new_text, changed = update_toml_family(text, terminal_family)
        # Validate TOML before replacing the live config.
        try:
            import tomllib
            tomllib.loads(new_text)
        except Exception:
            return "", "invalid TOML after font update"
        if changed or read_text(toml_path) != new_text:
            write_text(toml_path, new_text)
        return str(toml_path), ""
    if yml_path.exists():
        text = read_text(yml_path)
        backup_once(yml_path)
        block_begin = "# BEGIN cyan1de FONT"
        block_end = "# END cyan1de FONT"
        block = (block_begin + "\n  normal:\n    family: \"" + terminal_family
                 + '"\n    style: Regular\n' + block_end + "\n")
        if block_begin in text and block_end in text:
            new_text = re.sub(re.escape(block_begin) + r".*?" + re.escape(block_end)
                              + r"\n?", block, text, count=1, flags=re.S)
        else:
            match = re.search(r"^font:\s*$", text, re.M)
            if match:
                new_text = text[:match.end()] + "\n" + block + text[match.end():]
            else:
                new_text = text.rstrip("\n") + "\nfont:\n" + block
        write_text(yml_path, new_text)
        return str(yml_path), ""
    # JSON config
    try:
        data = json.loads(read_text(json_path) or "{}")
        data.setdefault("font", {}).setdefault("normal", {})["family"] = terminal_family
        backup_once(json_path)
        write_text(json_path, json.dumps(data, indent=2) + "\n")
        return str(json_path), ""
    except Exception as exc:
        return "", str(exc)


def firefox_profiles():
    profiles = []
    for root in FIREFOX_DIRS:
        if not root.is_dir():
            continue
        ini = root / "profiles.ini"
        if ini.is_file():
            parser = configparser.ConfigParser(interpolation=None)
            try:
                parser.read(ini, encoding="utf-8")
                for section in parser.sections():
                    if not section.lower().startswith("profile"):
                        continue
                    raw = parser.get(section, "Path", fallback="").strip()
                    if not raw:
                        continue
                    candidate = Path(raw)
                    if not candidate.is_absolute():
                        candidate = root / raw
                    if candidate.is_dir() and candidate not in profiles:
                        profiles.append(candidate)
            except Exception:
                pass
        try:
            for candidate in root.glob("*.default*"):
                if candidate.is_dir() and candidate not in profiles:
                    profiles.append(candidate)
        except Exception:
            pass
    return profiles


def firefox_css(family, mono_family):
    proportional = []
    for fallback in (family, NERD_FALLBACK, EMOJI_FALLBACK):
        if fallback and fallback not in proportional:
            proportional.append(fallback)
    mono_fallbacks = []
    for fallback in (mono_family, NERD_MONO):
        if fallback and fallback not in mono_fallbacks:
            mono_fallbacks.append(fallback)
    prop_list = ", ".join('"' + f + '"' for f in proportional)
    mono_list = ", ".join('"' + f + '"' for f in mono_fallbacks)
    return f'''/* # BEGIN cyan1de FONT */
* {{
  font-family: {prop_list}, sans-serif !important;
}}
code, pre, kbd, samp, tt {{
  font-family: {mono_list}, monospace !important;
}}
/* # END cyan1de FONT */
'''


def firefox_user_js(family, mono_family):
    def pref(name, value):
        return 'user_pref("' + name + '", ' + json.dumps(value) + ');'
    lines = [
        "/* # BEGIN cyan1de FONT */",
        pref("toolkit.legacyUserProfileCustomizations.stylesheets", True),
    ]
    # Cover the Western, Unicode and Cyrillic language groups Firefox uses as
    # fallbacks for pages that do not request a specific language group.
    for script in ("x-western", "x-unicode", "x-cyrillic"):
        lines.extend([
            pref("font.name.sans-serif." + script, family),
            pref("font.name.serif." + script, family),
            pref("font.name.monospace." + script, mono_family),
            pref("font.default." + script, "sans-serif"),
        ])
    lines.append("/* # END cyan1de FONT */")
    return "\n".join(lines) + "\n"


def replace_css_block(text, block):
    pattern = re.compile(
        r"/\*\s*(?:#\s*)?BEGIN cyan1de FONT\s*\*/.*?"
        r"/\*\s*(?:#\s*)?END cyan1de FONT\s*\*/\n?", re.S)
    if pattern.search(text):
        return pattern.sub(block, text, count=1)
    if text and not text.endswith("\n"):
        text += "\n"
    if text and not text.endswith("\n\n"):
        text += "\n"
    return text + block


def replace_js_block(text, block):
    return replace_css_block(text, block)


def apply_firefox(family, mono_family):
    profiles = firefox_profiles()
    applied = []
    for profile in profiles:
        try:
            backup_once(profile / "user.js")
            user_js = profile / "user.js"
            write_text(user_js, replace_js_block(
                read_text(user_js), firefox_user_js(family, mono_family)))
            chrome = profile / "chrome"
            chrome.mkdir(parents=True, exist_ok=True)
            css = firefox_css(family, mono_family)
            for name in ("userChrome.css", "userContent.css"):
                path = chrome / name
                backup_once(path)
                write_text(path, replace_css_block(read_text(path), css))
            applied.append(str(profile))
        except Exception:
            continue
    return applied


def cmd_apply(family):
    family = (family or "").strip()
    if not family:
        emit({"ok": False, "error": "No font family was provided"}, 1)
    fams = families_raw()
    if family not in fams:
        # Accept a case-insensitive match to an installed family.
        match = next((f for f in fams if f.lower() == family.lower()), "")
        if not match:
            emit({"ok": False, "error": "Font family is not installed: " + family,
                  "families": fams}, 1)
        family = match
    mono_font = family if is_monospace(family) else NERD_MONO
    applied = []
    skipped = []
    errors = []

    try:
        applied.append("fontconfig:" + apply_fontconfig(family, mono_font))
    except Exception as exc:
        errors.append("fontconfig: " + str(exc))

    for path in apply_gtk(family):
        applied.append("gtk:" + path)

    try:
        applied.append("qt6ct:" + apply_qt6ct(family))
    except Exception as exc:
        errors.append("qt6ct: " + str(exc))

    try:
        alacritty_path, alacritty_error = apply_alacritty(family, mono_font)
        if alacritty_path:
            applied.append("alacritty:" + alacritty_path)
        elif alacritty_error:
            skipped.append("alacritty: " + alacritty_error)
        else:
            skipped.append("alacritty")
    except Exception as exc:
        errors.append("alacritty: " + str(exc))

    firefox = apply_firefox(family, mono_font)
    if firefox:
        applied.extend("firefox:" + p for p in firefox)
    else:
        skipped.append("firefox: no profiles found")

    if shutil.which("gsettings"):
        code, _out, _err = run(["gsettings", "set", "org.gnome.desktop.interface",
                                "font-name", family + " 10"], timeout=6)
        if code == 0:
            applied.append("gsettings:font-name")
        else:
            skipped.append("gsettings")

    message = "Applied " + family + " across " + ", ".join(
        sorted(set(item.split(":", 1)[0] for item in applied)))
    if not is_monospace(family):
        message += "; Alacritty paired with " + mono_font
    if skipped:
        message += " (" + "; ".join(skipped) + ")"
    emit({
        "ok": True,
        "family": family,
        "monospace": is_monospace(family),
        "terminalFamily": mono_font,
        "applied": applied,
        "skipped": skipped,
        "errors": errors,
        "message": message,
    })



def cmd_ensure_style():
    """Apply the font required by the saved UI style on session startup."""
    data = {}
    try:
        raw = (CONFIG / "quickshell" / "settings.json").read_text(
            encoding="utf-8", errors="replace")
        parsed = json.loads(raw)
        if isinstance(parsed, dict):
            data = parsed
    except Exception:
        data = {}

    ui_style = data.get("uiStyle") if isinstance(data, dict) else ""
    fonts = data.get("fonts") if isinstance(data, dict) else {}
    if not isinstance(fonts, dict):
        fonts = {}
    custom = fonts.get("custom") is True
    saved_family = str(fonts.get("family") or "").strip()

    if custom and saved_family:
        family = saved_family
    elif ui_style == "m3_expressive":
        family = google_sans_family() or "Google Sans"
    else:
        family = DEFAULT_FONT

    fams = families_raw()
    resolved = next((f for f in fams if f.lower() == family.lower()), "")
    if not resolved and family == DEFAULT_FONT:
        resolved = next((f for f in fams
                         if f.lower().startswith("jetbrainsmono nerd font")), "")
    if not resolved:
        emit({
            "ok": False,
            "family": family,
            "error": "Style font is not installed: " + family,
        }, 1)
    family = resolved

    fontconfig_text = read_text(FONTCONFIG_FILE)
    gtk_text = read_text(GTK_FILES[0])
    family_tag = "<string>" + xml_escape(family) + "</string>"
    if (family_tag in fontconfig_text
            and ("gtk-font-name=" + family + " ") in gtk_text):
        emit({
            "ok": True,
            "family": family,
            "applied": False,
            "message": family + " already active",
        })
    cmd_apply(family)

def main():
    args = sys.argv[1:]
    if not args:
        emit({"ok": False, "error": "Missing command"}, 1)
    cmd = args[0]
    if cmd == "list":
        cmd_list()
    elif cmd == "validate":
        cmd_validate(args[1] if len(args) > 1 else "")
    elif cmd == "provision-google-sans":
        cmd_provision_google_sans()
    elif cmd == "apply":
        cmd_apply(args[1] if len(args) > 1 else "")
    elif cmd == "ensure-style":
        cmd_ensure_style()
    else:
        emit({"ok": False, "error": "Unknown command: " + cmd}, 1)


if __name__ == "__main__":
    main()
