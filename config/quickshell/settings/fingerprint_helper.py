#!/usr/bin/env python3
"""Privileged helper for cyan1de fingerprint settings.

The Settings QML process has no TTY for sudo, so this helper takes the user's
password on stdin (never argv), exposes it to sudo only through a private
askpass file, and streams fprintd-enroll output for the hand-picker UI.
It can also delete an enrolled fingerprint and enable or disable the managed
pam_fprintd blocks in /etc/pam.d/sudo and /etc/pam.d/polkit-1.
"""

import os
import signal
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

ASKPASS = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                       "fingerprint_askpass.sh")
PAM_BEGIN = "# BEGIN cyan1de FINGERPRINT SUDO"
PAM_END = "# END cyan1de FINGERPRINT SUDO"
PAM_LINE = "auth        sufficient      pam_fprintd.so"
PAM_FPRINTD_MODULE = "/usr/lib/security/pam_fprintd.so"
DEFAULT_PAM_FILES = ["/etc/pam.d/sudo", "/etc/pam.d/sudo-i"]

POLKIT_PAM_BEGIN = "# BEGIN cyan1de FINGERPRINT POLKIT"
POLKIT_PAM_END = "# END cyan1de FINGERPRINT POLKIT"
POLKIT_PAM_FILE = "/etc/pam.d/polkit-1"
POLKIT_VENDOR_PAM_FILE = "/usr/lib/pam.d/polkit-1"


def error(message, code=1):
    print(message, file=sys.stderr, flush=True)
    return code


def read_password():
    line = sys.stdin.readline()
    if line.endswith("\n"):
        line = line[:-1]
    if line.endswith("\r"):
        line = line[:-1]
    return line


def make_askpass_env(password):
    runtime = os.environ.get("XDG_RUNTIME_DIR", "")
    directory = runtime if runtime and os.path.isdir(runtime) \
        and os.access(runtime, os.W_OK) else None
    fd, path = tempfile.mkstemp(prefix="cyan1de-fp-askpass-", suffix=".txt",
                                dir=directory)
    os.fchmod(fd, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as handle:
        handle.write(password + "\n")
    env = dict(os.environ)
    env["SUDO_ASKPASS"] = ASKPASS
    env["CYAN1DE_FP_ASKPASS_FILE"] = path
    env["SUDO_ASKPASS_REQUIRE"] = "force"
    env["LC_ALL"] = "C"
    return env, path


def validate_sudo(env):
    try:
        result = subprocess.run(
            ["sudo", "-A", "-p", "", "-k", "-v"],
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            text=True,
            errors="replace",
        )
    except FileNotFoundError:
        return -1, "sudo is not available"
    if result.returncode == 0:
        return 0, ""
    detail = (result.stderr or "").lower()
    if "incorrect password" in detail or "sorry, try again" in detail \
            or "authentication failure" in detail:
        return 200, "Incorrect password"
    if "not in the sudoers" in detail or "not allowed" in detail:
        return 1, "This account cannot use sudo"
    detail = (result.stderr or "").strip()
    return 1, detail or "Could not authorize with sudo"


def transform_pam_text(original, enable, begin=PAM_BEGIN, end=PAM_END,
                       line=PAM_LINE):
    lines = original.splitlines()
    out = []
    index = 0
    while index < len(lines):
        current = lines[index]
        if current.strip() == begin:
            close = index + 1
            while close < len(lines) and lines[close].strip() != end:
                close += 1
            if close < len(lines):
                index = close + 1
                continue
        out.append(current)
        index += 1
    if enable:
        insert_at = len(out)
        for index, current in enumerate(out):
            if current.lstrip().startswith("auth"):
                insert_at = index
                break
        out[insert_at:insert_at] = [begin, line, end]
    return ("\n".join(out).rstrip("\n") + "\n") if out else ""


def atomic_write_file(path, text, mode, uid=None, gid=None):
    directory = os.path.dirname(path) or "."
    fd, temp = tempfile.mkstemp(prefix=".cyan1de-pam-", dir=directory)
    try:
        os.fchmod(fd, mode)
        if uid is not None:
            try:
                os.fchown(fd, uid, gid if gid is not None else -1)
            except OSError:
                pass
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(text)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temp, path)
    except Exception:
        try:
            os.unlink(temp)
        except OSError:
            pass
        raise


def update_pam_file(path, enable, begin=PAM_BEGIN, end=PAM_END,
                    line=PAM_LINE):
    original = Path(path).read_text(encoding="utf-8")
    updated = transform_pam_text(original, enable, begin, end, line)
    if updated == original:
        return False
    info = os.stat(path)
    atomic_write_file(path, updated, stat.S_IMODE(info.st_mode),
                      info.st_uid, info.st_gid)
    return True


def apply_sudo_pam(enable):
    paths = [path for path in DEFAULT_PAM_FILES if os.path.exists(path)]
    if not paths:
        return error("No /etc/pam.d/sudo file was found")
    if enable and not os.path.exists(PAM_FPRINTD_MODULE):
        return error("pam_fprintd.so is missing — install fprintd first")
    for path in paths:
        try:
            update_pam_file(path, enable)
        except Exception as exc:
            return error("Could not update %s: %s" % (path, exc))
    # Enabling an already-enabled stack or disabling a missing block is
    # idempotent and still reports success.
    print("ok", flush=True)
    return 0


def apply_polkit_pam(enable):
    target = POLKIT_PAM_FILE
    vendor = POLKIT_VENDOR_PAM_FILE
    if enable and not os.path.exists(PAM_FPRINTD_MODULE):
        return error("pam_fprintd.so is missing — install fprintd first")
    if os.path.exists(target):
        original = Path(target).read_text(encoding="utf-8")
        updated = transform_pam_text(original, enable,
                                     POLKIT_PAM_BEGIN, POLKIT_PAM_END)
        if updated != original:
            try:
                info = os.stat(target)
                atomic_write_file(target, updated, stat.S_IMODE(info.st_mode),
                                  info.st_uid, info.st_gid)
            except Exception as exc:
                return error("Could not update %s: %s" % (target, exc))
        if not enable and os.path.exists(vendor):
            try:
                vendor_text = Path(vendor).read_text(encoding="utf-8")
                if updated.rstrip("\n") == vendor_text.rstrip("\n"):
                    # Restore the vendor fallback instead of leaving a
                    # redundant override in /etc/pam.d.
                    os.unlink(target)
            except OSError:
                pass
        print("ok", flush=True)
        return 0
    if not enable:
        # Disabling when the override was already absent is idempotent.
        print("ok", flush=True)
        return 0
    if not os.path.exists(vendor):
        return error("No system polkit-1 PAM file was found — install polkit first")
    try:
        original = Path(vendor).read_text(encoding="utf-8")
        updated = transform_pam_text(original, True,
                                     POLKIT_PAM_BEGIN, POLKIT_PAM_END)
        info = os.stat(vendor)
        atomic_write_file(target, updated, stat.S_IMODE(info.st_mode),
                          info.st_uid, info.st_gid)
    except Exception as exc:
        return error("Could not create %s: %s" % (target, exc))
    print("ok", flush=True)
    return 0


def apply_pam(target, enable):
    if target == "sudo":
        return apply_sudo_pam(enable)
    if target == "polkit":
        return apply_polkit_pam(enable)
    return error("Unknown PAM target: " + str(target))


def _terminate(signum, frame):
    raise KeyboardInterrupt


def _stop_process_group(process):
    for sig in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(process.pid, sig)
        except OSError:
            try:
                process.send_signal(sig)
            except OSError:
                pass
        try:
            process.wait(timeout=3)
            return
        except subprocess.TimeoutExpired:
            continue
        except OSError:
            return


def stream_enroll(args, env):
    if len(args) < 2:
        return error("Usage: fingerprint_helper.py enroll <finger> <username>")
    finger, username = args[0], args[1]
    if not finger or not username:
        return error("Missing fingerprint target")
    command = ["sudo", "-A", "-p", "", "fprintd-enroll",
               "-f", finger, username]
    try:
        process = subprocess.Popen(
            command,
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            bufsize=1,
            errors="replace",
            start_new_session=True,
        )
    except FileNotFoundError:
        return error("sudo is not available")
    try:
        if process.stdout is not None:
            for line in process.stdout:
                sys.stdout.write(line)
                sys.stdout.flush()
        return process.wait()
    except KeyboardInterrupt:
        _stop_process_group(process)
        return 130


def delete_finger(args, env):
    if len(args) < 2:
        return error("Usage: fingerprint_helper.py delete <finger> <username>")
    finger, username = args[0], args[1]
    if not finger or not username:
        return error("Missing fingerprint target")
    command = ["sudo", "-A", "-p", "", "fprintd-delete",
               username, "-f", finger]
    try:
        result = subprocess.run(
            command,
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            errors="replace",
        )
    except FileNotFoundError:
        return error("sudo is not available")
    if result.returncode != 0:
        detail = (result.stderr or result.stdout or "").strip()
        return error(detail or "Could not remove fingerprint")
    if result.stdout:
        print(result.stdout.strip(), flush=True)
    return 0


PAM_ACTIONS = {
    "pam-enable": ("sudo", "enable"),
    "pam-disable": ("sudo", "disable"),
    "polkit-enable": ("polkit", "enable"),
    "polkit-disable": ("polkit", "disable"),
}


def main(argv):
    if len(argv) >= 3 and argv[1] == "--apply-pam":
        if len(argv) == 3:
            target, mode = "sudo", argv[2]
        elif len(argv) == 4:
            target, mode = argv[2], argv[3]
        else:
            return error("Usage: fingerprint_helper.py --apply-pam "
                         "[sudo|polkit] <enable|disable>")
        if mode not in ("enable", "disable"):
            return error("Unknown PAM mode")
        return apply_pam(target, mode == "enable")
    if len(argv) < 2:
        return error(
            "Usage: fingerprint_helper.py "
            "enroll|delete|pam-enable|pam-disable|polkit-enable|polkit-disable"
        )
    action = argv[1]
    if action not in ("enroll", "delete") and action not in PAM_ACTIONS:
        return error("Unknown action: " + action)
    password = read_password()
    if not password:
        return error("Password is required")
    env, askpass_path = make_askpass_env(password)
    try:
        code, message = validate_sudo(env)
        if code != 0:
            if code == 200:
                return error("Incorrect password", 200)
            return error(message)
        if action == "enroll":
            return stream_enroll(argv[2:], env)
        if action == "delete":
            return delete_finger(argv[2:], env)
        target, mode = PAM_ACTIONS[action]
        result = subprocess.run(
            ["sudo", "-A", "-p", "", sys.executable,
             os.path.abspath(__file__), "--apply-pam", target, mode],
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            errors="replace",
        )
        if result.returncode != 0:
            detail = (result.stderr or "").strip()
            label = "sudo" if target == "sudo" else "polkit"
            return error(detail or ("Could not update %s authentication" % label))
        print((result.stdout or "").strip(), flush=True)
        return 0
    finally:
        try:
            os.unlink(askpass_path)
        except OSError:
            pass


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, _terminate)
    signal.signal(signal.SIGINT, _terminate)
    try:
        sys.exit(main(sys.argv))
    except KeyboardInterrupt:
        sys.exit(130)
