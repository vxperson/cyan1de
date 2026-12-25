#!/usr/bin/env python3
"""cyan1de Processes helper — stdlib-only process sampling for Quickshell.

Usage:
    processes_helper.py watch [interval_ms]
        Stream one JSON object per line (a full snapshot) until killed.

    processes_helper.py signal <pid> <term|kill|stop|cont> <start>
        One-shot signal command. Prints {"ok": true} on success or
        {"ok": false, "error": "..."} when the action was refused or failed.
        <start> is the process's "start" from the snapshot, so a reused pid is
        never signalled.

    processes_helper.py selftest
        Assert-based check of the parser and the signal guards.

Everything is read from /proc, so the helper needs nothing beyond the Python
standard library — the same contract as files_helper.py and store.py.
"""

import json
import os
import pwd
import signal
import sys
import time

SIGMAP = {
    "term": signal.SIGTERM,
    "kill": signal.SIGKILL,
    "stop": signal.SIGSTOP,
    "cont": signal.SIGCONT,
}

_user_cache = {}


def _read(path):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except OSError:
        return ""


def _user(uid):
    name = _user_cache.get(uid)
    if name is None:
        try:
            name = pwd.getpwuid(uid).pw_name
        except KeyError:
            name = str(uid)
        _user_cache[uid] = name
    return name


def _clock_ticks():
    try:
        return os.sysconf("SC_CLK_TCK")
    except (ValueError, OSError, AttributeError):
        return 100


def _cpu_totals():
    """Return (total_ticks, idle_ticks) from the aggregate cpu line."""
    for line in _read("/proc/stat").splitlines():
        if line.startswith("cpu "):
            vals = [int(p) for p in line.split()[1:]]
            total = sum(vals)
            idle = vals[3] + (vals[4] if len(vals) > 4 else 0)
            return total, idle
    return 0, 0


def _btime():
    for line in _read("/proc/stat").splitlines():
        if line.startswith("btime "):
            try:
                return int(line.split()[1])
            except ValueError:
                return 0
    return 0


def _meminfo():
    total = avail = 0
    for line in _read("/proc/meminfo").splitlines():
        if line.startswith("MemTotal:"):
            try:
                total = int(line.split()[1])
            except ValueError:
                pass
        elif line.startswith("MemAvailable:"):
            try:
                avail = int(line.split()[1])
            except ValueError:
                pass
    return total, avail


def _loadavg():
    try:
        return [float(x) for x in _read("/proc/loadavg").split()[:3]]
    except ValueError:
        return [0.0, 0.0, 0.0]


def _parse_stat(raw):
    """Parse /proc/<pid>/stat; comm may contain spaces and parens, so the
    fixed fields are taken after the last ')'."""
    close = raw.rfind(")")
    if close < 0:
        return None
    name = raw[raw.find("(") + 1:close]
    rest = raw[close + 2:].split()
    if len(rest) < 20:
        return None
    try:
        return {
            "name": name,
            "state": rest[0],
            "ppid": int(rest[1]),
            "utime": int(rest[11]),
            "stime": int(rest[12]),
            "nice": int(rest[16]),
            "threads": int(rest[17]),
            "starttime": int(rest[19]),
        }
    except ValueError:
        return None


def _parse_status(raw):
    uid = None
    rss = None
    for line in raw.splitlines():
        if line.startswith("Uid:"):
            try:
                uid = int(line.split()[1])
            except ValueError:
                pass
        elif line.startswith("VmRSS:"):
            try:
                rss = int(line.split()[1])
            except ValueError:
                pass
    return uid, rss


def _collect(prev_ticks, prev_wall, hz, btime):
    """Sample every process. Returns (procs, ticks, wall_time)."""
    now = time.time()
    procs = []
    ticks = {}
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        pid = int(entry)
        stat = _parse_stat(_read("/proc/%d/stat" % pid))
        if stat is None:
            continue
        ticks[pid] = stat["utime"] + stat["stime"]
        uid, rss = _parse_status(_read("/proc/%d/status" % pid))
        cmdline = _read("/proc/%d/cmdline" % pid).replace("\x00", " ").strip()
        exe = ""
        try:
            exe = os.readlink("/proc/%d/exe" % pid)
        except OSError:
            pass
        cpu = 0.0
        if prev_ticks is not None and prev_wall is not None and pid in prev_ticks:
            wall = now - prev_wall
            delta = ticks[pid] - prev_ticks[pid]
            if wall > 0 and delta >= 0:
                cpu = 100.0 * (delta / hz) / wall
        started = int(btime + stat["starttime"] / hz) if btime else 0
        procs.append({
            "pid": pid,
            "ppid": stat["ppid"],
            "name": stat["name"],
            "user": _user(uid) if uid is not None else "",
            "state": stat["state"],
            "cpu": round(cpu, 1),
            "rss": rss or 0,
            "threads": stat["threads"],
            "nice": stat["nice"],
            "started": started,
            "start": stat["starttime"],
            "mine": uid == os.getuid(),
            "cmd": cmdline,
            "exe": exe,
            "kthread": pid == 2 or stat["ppid"] == 2,
        })
    return procs, ticks, now


def _emit(obj):
    sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def cmd_watch(argv):
    interval = 1000
    if argv:
        try:
            interval = max(250, min(30000, int(argv[0])))
        except ValueError:
            pass
    interval = interval / 1000.0
    hz = _clock_ticks()
    btime = _btime()
    ncpu = os.cpu_count() or 1
    mem_total, mem_avail = _meminfo()

    # Prime the CPU counters so the first snapshot already carries real
    # deltas instead of zeros.
    _, prev_ticks, prev_wall = _collect(None, None, hz, btime)
    prev_cpu = _cpu_totals()

    while True:
        time.sleep(interval)
        try:
            procs, prev_ticks, prev_wall = _collect(prev_ticks, prev_wall, hz, btime)
            mem_total, mem_avail = _meminfo()
            cpu_total, cpu_idle = _cpu_totals()
            sys_cpu = 0.0
            total_delta = cpu_total - prev_cpu[0]
            idle_delta = cpu_idle - prev_cpu[1]
            if total_delta > 0 and idle_delta >= 0:
                sys_cpu = max(0.0, min(100.0, 100.0 * (1.0 - idle_delta / total_delta)))
            prev_cpu = (cpu_total, cpu_idle)
            _emit({
                "type": "snapshot",
                "t": round(time.time(), 3),
                "count": len(procs),
                "cpuCount": ncpu,
                "sysCpu": round(sys_cpu, 1),
                "loadavg": [round(v, 2) for v in _loadavg()],
                "memTotalKb": mem_total,
                "memAvailKb": mem_avail,
                "procs": procs,
            })
        except BrokenPipeError:
            return
        except OSError:
            return


def _err(message):
    _emit({"ok": False, "error": message})


def cmd_signal(argv):
    if len(argv) < 3:
        _err("usage: signal <pid> <term|kill|stop|cont> <start>")
        return
    try:
        pid = int(argv[0])
    except ValueError:
        _err("pid must be a number")
        return
    kind = argv[1].lower()
    if kind not in SIGMAP:
        _err("unknown signal '" + kind + "'")
        return
    if pid < 1:
        _err("refusing to signal pid " + str(pid))
        return
    if pid == os.getpid():
        _err("refusing to signal this helper")
        return
    stat = _parse_stat(_read("/proc/%d/stat" % pid))
    uid = _parse_status(_read("/proc/%d/status" % pid))[0]
    if stat is None or uid is None:
        _err("no such process")
        return
    if str(stat["starttime"]) != argv[2]:
        _err("that process has already exited")
        return
    if uid != os.getuid():
        _err("process belongs to another user")
        return
    try:
        os.kill(pid, SIGMAP[kind])
    except ProcessLookupError:
        _err("process exited before the signal landed")
        return
    except PermissionError:
        _err("permission denied")
        return
    _emit({"ok": True})


def selftest():
    import subprocess

    parsed = _parse_stat("7 (a) b) S 1 " + " ".join(str(i) for i in range(30)))
    assert parsed["name"] == "a) b" and parsed["ppid"] == 1

    def run(*args):
        out = subprocess.check_output([sys.executable, __file__, "signal", *args])
        return json.loads(out)

    child = subprocess.Popen(["sleep", "30"])
    try:
        start = str(_parse_stat(_read("/proc/%d/stat" % child.pid))["starttime"])
        assert not run(str(child.pid), "kill", "0")["ok"]  # reused pid
        assert not run("-1", "kill", start)["ok"]
        assert not run(str(child.pid), "hup", start)["ok"]
        assert child.poll() is None
        assert run(str(child.pid), "term", start) == {"ok": True}
        assert child.wait(timeout=5) == -signal.SIGTERM
    finally:
        child.kill()
    print("ok")


def main():
    args = sys.argv[1:]
    if not args:
        sys.stderr.write(__doc__)
        sys.exit(2)
    cmd = args[0]
    if cmd == "watch":
        cmd_watch(args[1:])
    elif cmd == "signal":
        cmd_signal(args[1:])
    elif cmd == "selftest":
        selftest()
    else:
        sys.stderr.write("unknown command '" + cmd + "'\n")
        sys.exit(2)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit(0)