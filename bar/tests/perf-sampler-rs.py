#!/usr/bin/env python3
"""Tests for the Rust build of the Performance Center sampler (bar/services/perf-sampler).

Run: cargo build --release --manifest-path bar/services/perf-sampler/Cargo.toml
     python bar/tests/perf-sampler-rs.py
Builds nothing. Runs the release binary as a subprocess (a) against the live /proc and (b) against a
fixture /proc + /sys tree (ISLA_PERF_PROC / ISLA_PERF_SYS), where the Python helper is run in lockstep
on the same fixture and every answer must match it value for value (timing fields excepted).
Termination is tested only on a disposable `sleep` child started by this test.
"""
import copy
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
SERVICES = os.path.join(HERE, "..", "services")
RS_BIN = os.path.join(SERVICES, "perf-sampler", "target", "release", "azog-perf-sampler")
PY_HELPER = os.path.join(SERVICES, "perf_sampler.py")
SPEC = importlib.util.spec_from_file_location("perf_sampler", PY_HELPER)
ps = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ps)

failures = []


def check(name, cond, detail=""):
    print(("PASS " if cond else "FAIL ") + name + (f"  ({detail})" if detail and not cond else ""))
    if not cond:
        failures.append(name)


if not os.access(RS_BIN, os.X_OK):
    print(f"FAIL binary missing: {RS_BIN} (cargo build --release --manifest-path bar/services/perf-sampler/Cargo.toml)")
    sys.exit(1)


class Helper:
    def __init__(self, cmd, env=None):
        self.p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True,
                                  env=dict(os.environ, **(env or {})))

    def send_raw(self, line):
        self.p.stdin.write(line + "\n")
        self.p.stdin.flush()
        return json.loads(self.p.stdout.readline())

    def ask(self, obj):
        return self.send_raw(json.dumps(obj))

    def close(self):
        self.p.stdin.close()
        return self.p.wait(timeout=5)


# ---- value-shape comparison (types only) ----------------------------------------------------

def shape(v):
    if v is None:
        return None
    if isinstance(v, bool):
        return "bool"
    if isinstance(v, (int, float)):
        return "num"
    if isinstance(v, str):
        return "str"
    if isinstance(v, list):
        out = None
        for x in v:
            out = merge(out, shape(x))
        return ["list", out]
    return {k: shape(x) for k, x in v.items()}


def merge(a, b):
    """Union of two shapes; None (null / empty list) is a wildcard."""
    if a is None:
        return b
    if b is None:
        return a
    if isinstance(a, dict) and isinstance(b, dict):
        return {k: merge(a.get(k), b.get(k)) for k in set(a) | set(b)}
    if isinstance(a, list) and isinstance(b, list):
        return ["list", merge(a[1], b[1])]
    return a


def compat(a, b, path=""):
    """List of differences between two shapes; null on either side matches anything."""
    if a is None or b is None:
        return []
    if isinstance(a, dict) and isinstance(b, dict):
        diffs = [f"{path}.{k}: key only in {'rust' if k in b else 'python'}" for k in set(a) ^ set(b)]
        for k in set(a) & set(b):
            diffs += compat(a[k], b[k], f"{path}.{k}")
        return diffs
    if isinstance(a, list) and isinstance(b, list):
        return compat(a[1], b[1], path + "[]")
    return [] if a == b else [f"{path}: {a} vs {b}"]


# ---- fixture /proc + /sys -------------------------------------------------------------------

def put(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)


# pid, comm, cmdline args, rss pages, ticks per step, ppid, flags, threads
PROCS = [
    (1, "init", ["/sbin/init"], 600, 1, 0, 4194560, 1),
    (2, "kthreadd", [], 0, 0, 0, 2129984, 1),
    (3, "kworker/0:1", [], 0, 7, 2, 69238880, 1),
    (100, "quickshell", ["/usr/bin/quickshell", "-c", "isla"], 25600, 90, 1, 4194560, 12),
    (101, "python3", ["python3", "/x/perf_sampler.py"], 4600, 30, 100, 4194560, 1),
    (102, "sleep", ["sleep", "60"], 100, 0, 101, 4194560, 1),
    (10, "Beta", ["/usr/bin/Beta", "--x"], 2560, 101, 1, 4194560, 2),
    (11, "alpha", ["alpha"], 2600, 102, 1, 4194560, 3),
    (12, "longprogramname", ["/opt/longprogramname-extra", "--y"], 5120, 0, 1, 4194560, 1),
    (13, "app", ["/opt/app/app --type=renderer --flag"], 300, 250, 1, 4194560, 4),
    (14, "we ird) (x", ["weird"], 100, 3, 1, 4194560, 1),
    (15, "Zed", ["/bin/zed"], 99999, 55, 1, 4194560, 1),
]
STEP_TOTAL = 1000  # jiffies of the aggregate cpu line per step


def pid_stat(pid, comm, ppid, flags, threads, start, utime, rss):
    return (f"{pid} ({comm}) S {ppid} {pid} {pid} 0 -1 {flags} 10 0 0 0 {utime} 0 0 0 20 0 {threads} 0 "
            f"{start} 1000 {rss} 18446744073709551615 0 0 0 0\n")


def write_state(proc, sysd, n, extra_procs=()):
    """Counters grow linearly with step n so every step has the same deltas (same CPU %)."""
    put(f"{proc}/stat", f"cpu  {200 * n + 100} 0 {200 * n + 100} {500 * n + 700} {100 * n + 100} 0 0 0 0 0\n"
        f"cpu0 {100 * n + 50} 0 {100 * n + 50} {250 * n + 350} {50 * n + 50} 0 0 0 0 0\n"
        f"cpu1 {100 * n + 50} 0 {100 * n + 50} {250 * n + 350} {50 * n + 50} 0 0 0 0 0\n"
        f"ctxt 10\nbtime 1700000000\nprocs_running 2\n")
    put(f"{proc}/meminfo", "MemTotal: 16000000 kB\nMemFree: 1000000 kB\nMemAvailable: 9000000 kB\nBuffers: 500000 kB\n"
        "Cached: 6000000 kB\nSwapCached: 5 kB\nSReclaimable: 700000 kB\nShmem: 200000 kB\nSwapTotal: 8000000 kB\nSwapFree: 7000000 kB\n")
    put(f"{proc}/loadavg", "0.50 0.40 0.30 1/200 999\n")
    put(f"{proc}/uptime", "1234.50 5000.00\n")
    put(f"{proc}/cpuinfo", "processor\t: 0\nmodel name\t: Fixture  CPU  9000\n")
    put(f"{proc}/net/dev", "Inter-|   Receive |  Transmit\n face |bytes packets errs drop fifo frame compressed multicast|bytes packets errs drop fifo colls carrier compressed\n"
        f"    lo: 100 1 0 0 0 0 0 0 100 1 0 0 0 0 0 0\n  eth0: {1000 * n + 5000} 5 0 0 0 0 0 0 {500 * n + 100} 5 0 0 0 0 0 0\n"
        f"   br0: 7 1 0 0 0 0 0 0 7 1 0 0 0 0 0 0\n")
    put(f"{proc}/diskstats", f"   8       0 sda 100 0 {2000 * n + 1000} 50 30 0 {800 * n + 100} 20 0 {40 * n + 400} 70 0 0 0 0\n"
        f" 254       0 dm-0 1 0 8 0 0 0 0 0 0 0 0 0 0 0 0\n")
    put(f"{proc}/self/mounts", "/dev/fakeroot / ext4 rw 0 0\n/dev/fakeroot /home btrfs rw 0 0\n/dev/gone /nonexistent-xyz ext4 rw 0 0\n"
        "tmpfs /tmp tmpfs rw 0 0\n/dev/loop0 /snap squashfs ro 0 0\n")
    put(f"{proc}/self/stat", pid_stat(5555, "azog-perf", 1, 0, 1, 77, 0, 321))
    put(f"{proc}/100/io", "rchar: 1\nwchar: 2\nread_bytes: 5\nwrite_bytes: 7\n")
    put(f"{proc}/100/smaps_rollup", "Rss: 100 kB\nPss: 100 kB\nPss_Anon: 5 kB\n")
    for fd in range(3):
        put(f"{proc}/100/fd/{fd}", "")
    for pid, comm, args, rss, inc, ppid, flags, threads in list(PROCS) + list(extra_procs):
        put(f"{proc}/{pid}/stat", pid_stat(pid, comm, ppid, flags, threads, 1000 + pid, 40 + inc * n, rss))
        if args:
            put(f"{proc}/{pid}/cmdline", "\0".join(args) + "\0")
        else:
            put(f"{proc}/{pid}/cmdline", "")
    put(f"{sysd}/class/net/eth0/device/x", "")
    put(f"{sysd}/class/net/eth0/operstate", "up\n")
    put(f"{sysd}/class/net/br0/operstate", "down\n")
    put(f"{sysd}/block/sda/device/model", "FakeDisk 1TB   \n")
    put(f"{sysd}/class/hwmon/hwmon0/name", "coretemp\n")
    put(f"{sysd}/class/hwmon/hwmon0/temp1_input", "70000\n")
    put(f"{sysd}/class/hwmon/hwmon0/temp1_label", "Package id 0\n")
    put(f"{sysd}/class/hwmon/hwmon0/temp1_max", "80000\n")
    put(f"{sysd}/class/hwmon/hwmon1/name", "nvme\n")
    put(f"{sysd}/class/hwmon/hwmon1/temp1_input", "41500\n")
    put(f"{sysd}/class/drm/card0/device/vendor", "0x10de\n")
    put(f"{sysd}/class/drm/card0/device/power/runtime_status", "suspended\n")
    put(f"{sysd}/class/drm/card1/device/vendor", "0x8086\n")
    put(f"{sysd}/class/drm/card1/gt_act_freq_mhz", "350\n")
    put(f"{sysd}/class/drm/card1/gt_max_freq_mhz", "1100\n")
    os.makedirs(f"{sysd}/class/drm/card0-HDMI-A-1", exist_ok=True)


def norm(msg):
    """Drop timing and values that depend on wall-clock between the two helpers."""
    m = copy.deepcopy(msg)
    if m.get("op") != "sample":
        return m
    for k in ("t", "dt"):
        m.pop(k, None)
    if "sampler" in m:
        m["sampler"] = {"rss": m["sampler"]["rss"]}
    tag = lambda v: None if v is None else "num"
    for i in m["net"]["interfaces"]:
        i["rx"], i["tx"] = tag(i["rx"]), tag(i["tx"])
    m["net"]["rx"], m["net"]["tx"] = tag(m["net"]["rx"]), tag(m["net"]["tx"])
    for d in m["disk"]["devices"]:
        d["read"], d["write"], d["busy"] = tag(d["read"]), tag(d["write"]), tag(d["busy"])
    m["disk"]["read"], m["disk"]["write"] = tag(m["disk"]["read"]), tag(m["disk"]["write"])
    m["disk"]["filesystems"] = [(f["mount"], f["device"], f["fs"]) for f in m["disk"]["filesystems"]]
    return m


def same(a, b, path=""):
    if isinstance(a, dict) and isinstance(b, dict):
        if list(a.keys()) != list(b.keys()):
            return [f"{path}: keys/order {list(a.keys())} vs {list(b.keys())}"]
        out = []
        for k in a:
            out += same(a[k], b[k], f"{path}.{k}")
        return out
    if isinstance(a, list) and isinstance(b, list):
        if len(a) != len(b):
            return [f"{path}: len {len(a)} vs {len(b)}"]
        out = []
        for i, (x, y) in enumerate(zip(a, b)):
            out += same(x, y, f"{path}[{i}]")
        return out
    if isinstance(a, float) or isinstance(b, float):
        ok = isinstance(a, (int, float)) and isinstance(b, (int, float)) and abs(a - b) <= 1e-9 * max(1, abs(a), abs(b))
        return [] if ok else [f"{path}: {a!r} vs {b!r}"]
    return [] if a == b and type(a) is type(b) else [f"{path}: {a!r} vs {b!r}"]


# ---- (b) fixture: lockstep with the Python helper ----------------------------------------------

with tempfile.TemporaryDirectory() as root:
    proc, sysd = f"{root}/proc", f"{root}/sys"
    env = {"ISLA_PERF_PROC": proc, "ISLA_PERF_SYS": sysd, "ISLA_PERF_SHELL_PID": "100"}
    write_state(proc, sysd, 0)
    rs = Helper([RS_BIN], env)
    py = Helper([sys.executable, PY_HELPER], env)
    step = [0]

    def both(req):
        step[0] += 1
        write_state(proc, sysd, step[0])
        return rs.ask(req), py.ask(req)

    base = {"op": "sample", "gpu": False}
    r0, p0 = both(dict(base, seq=1))
    check("fixture: first sample matches Python", not same(norm(r0), norm(p0)), same(norm(r0), norm(p0))[:3])
    check("fixture: first sample has no CPU %, dt is 0", r0["cpu"]["total"] is None and r0["dt"] == 0 and r0["seq"] == 1)
    r1, p1 = both(dict(base, seq=2, sort="pid", desc=False, scope="kernel"))
    d1 = same(norm(r1), norm(p1))
    check("fixture: second sample (kernel scope) matches Python", not d1, d1[:3])
    check("fixture: cpu total = 40 % and cores", abs(r1["cpu"]["total"] - 40.0) < 1e-9 and len(r1["cpu"]["cores"]) == 2)
    check("fixture: system/hwmon/mem", r1["system"]["cpuModel"] == "Fixture CPU 9000" and r1["cpu"]["temp"] == 70.0
          and r1["cpu"]["tempHigh"] == 80.0 and r1["cpu"]["tempCrit"] is None and r1["disk"]["temp"] == 41.5
          and r1["mem"]["used"] == 7000000 * 1024 and r1["mem"]["cache"] == 7000000 * 1024)
    check("fixture: only device-backed net/disks", [i["name"] for i in r1["net"]["interfaces"]] == ["eth0"]
          and [d["name"] for d in r1["disk"]["devices"]] == ["sda"] and r1["disk"]["devices"][0]["model"] == "FakeDisk 1TB")
    check("fixture: gpus asleep / intel unsupported busy", [(g["card"], g["note"]) for g in r1["gpus"]] ==
          [("card0", "asleep"), ("card1", "busy-unsupported")] and r1["gpus"][1]["freq"] == 350)
    check("fixture: filesystems dedupe by device", len(r1["disk"]["filesystems"]) == 1 and r1["disk"]["filesystems"][0]["device"] == "/dev/fakeroot")
    check("fixture: shell tree, helpers, ancestors", r1["shell"]["alive"] and r1["shell"]["pss"] == 100 * 1024 and r1["shell"]["fds"] == 3
          and r1["shell"]["io"] == {"read_bytes": 5, "write_bytes": 7}
          and {h["pid"] for h in r1["shell"]["helpers"]} == {101, 102} and len(r1["shell"]["ancestors"]) == 1)
    rows = {r["pid"]: r for r in r1["procs"]}
    check("fixture: names/cmd (truncated comm, electron argv, odd comm)", rows[12]["name"] == "longprogramname-extra"
          and rows[13]["name"] == "app" and rows[14]["name"] == "we ird) (x" and rows[10]["cmd"] == "/usr/bin/Beta --x"
          and rows[3]["kthread"] and rows[3]["cmd"] == "" and not rows[10]["kthread"] and rows[10]["mine"])
    check("fixture: process cpu is share of the machine", abs(rows[11]["cpu"] - 102 / STEP_TOTAL * 100) < 1e-9 and rows[10]["cpu"] < rows[11]["cpu"])
    check("fixture: counts include kernel threads", r1["counts"]["processes"] == len(PROCS) and r1["counts"]["threads"] == sum(p[7] for p in PROCS))
    all_rows = r1["procs"]
    check("fixture: sort=pid asc", [r["pid"] for r in all_rows] == sorted(r["pid"] for r in all_rows))

    n_cmp = 0
    for scope in ("mine", "all", "kernel"):
        a, b = both(dict(base, scope=scope, sort="pid", desc=False))
        d = same(norm(a), norm(b))
        check(f"fixture: scope={scope} matches Python", not d, d[:3])
        if scope == "all":
            check("scope all hides kernel threads", not any(r["kthread"] for r in a["procs"]) and len(a["procs"]) == len(PROCS) - 2)
        if scope == "kernel":
            check("scope kernel shows kernel threads", {2, 3} <= {r["pid"] for r in a["procs"]})
        if scope == "mine":
            check("scope mine = own user only", all(r["mine"] for r in a["procs"]) and not any(r["kthread"] for r in a["procs"]))
    for key in ("cpu", "mem", "name", "user", "pid", "bogus"):
        for desc in (True, False):
            a, b = both(dict(base, scope="all", sort=key, desc=desc))
            d = same(norm(a), norm(b))
            exp = [r["pid"] for r in ps.sort_rows(a["procs"], key, desc)]
            ok_order = [r["pid"] for r in a["procs"]] == exp
            check(f"fixture: sort={key} desc={desc} matches Python and sort_rows", not d and ok_order, (d[:2], [r["pid"] for r in a["procs"]], exp))
    for q in ("alpha", "ALPHA", "root", "100", "10", "zz-none", "/usr/bin", "perf_sampler", " "):
        a, b = both(dict(base, scope="kernel", query=q))
        d = same(norm(a), norm(b))
        check(f"fixture: query={q!r} matches Python", not d, d[:2])
    a, b = both(dict(base, query="alpha"))
    check("query filters rows", [r["pid"] for r in a["procs"]] == [11])
    key10 = f"10:{1010}"
    a, b = both(dict(base, query="zz-none", selected=key10))
    check("selected hidden by query is still reported", a["procs"] == [] and a["selectedKey"] == key10 and a["selected"]["pid"] == 10
          and not same(norm(a), norm(b)))
    a, b = both(dict(base, selected="10:1"))
    check("selected gone -> null", a["selected"] is None and a["selectedKey"] == "10:1" and not same(norm(a), norm(b)))
    a, b = both(dict(base))
    check("no selection -> no selected field", "selected" not in a and "selectedKey" not in a and "selected" not in b)
    a, b = both(dict(base, procs=False))
    check("procs=false omits procs", "procs" not in a and not same(norm(a), norm(b)))
    for _ in range(2):
        a, b = both(dict(base, procs=False, summaryOnly=True))
        check("summary: retains current shell CPU and PSS, skips census and topology",
              not same(norm(a), norm(b)) and "procs" not in a and a["counts"] is None
              and a["shell"]["alive"] and a["shell"]["pss"] == 100 * 1024
              and abs(a["shell"]["cpu"] - 9) < 1e-9 and not a["shell"]["helpers"])
    a, b = both(dict(base, procs=True, summaryOnly=True, query="alpha"))
    check("full sample after a summary: counts, topology and process CPU over the census interval",
          not same(norm(a), norm(b)) and a["counts"]["processes"] == len(PROCS)
          and {h["pid"] for h in a["shell"]["helpers"]} == {101, 102}
          and [r["pid"] for r in a["procs"]] == [11] and abs(a["procs"][0]["cpu"] - 10.2) < 1e-9)
    a, b = both(dict(base, seq={"a": [1, "x"]}, gpu=True))
    check("seq of any JSON type is echoed", a["seq"] == {"a": [1, "x"]} and not same(norm(a), norm(b)))
    # inspect / signal against the fixture (no process is touched: pid 102 is not real)
    ia = rs.ask({"op": "inspect", "key": "100:1100", "seq": 3})
    ib = py.ask({"op": "inspect", "key": "100:1100", "seq": 3})
    check("fixture: inspect matches Python", not same(ia, ib), same(ia, ib)[:3])
    ia = rs.ask({"op": "inspect", "key": "100:1"})
    check("inspect wrong start -> gone", ia == {"op": "inspect", "key": "100:1", "error": "gone"})
    check("inspect malformed key -> error op", rs.ask({"op": "inspect", "key": "abc"})["op"] == "error")
    check("fixture: signal on fixture pid with wrong start -> gone", rs.ask({"op": "signal", "key": "100:1", "sig": "TERM"})["error"] == "gone")
    check("rust exits 0 when stdin closes", rs.close() == 0)
    py.close()

# MAX_ROWS cap
with tempfile.TemporaryDirectory() as root:
    proc, sysd = f"{root}/proc", f"{root}/sys"
    extra = [(5000 + i, f"p{i}", [f"/bin/p{i}"], 10, 1, 1, 4194560, 1) for i in range(2100)]
    write_state(proc, sysd, 0, extra)
    h = Helper([RS_BIN], {"ISLA_PERF_PROC": proc, "ISLA_PERF_SYS": sysd, "ISLA_PERF_SHELL_PID": "100"})
    a = h.ask({"op": "sample", "gpu": False, "sort": "pid", "desc": False})
    check("MAX_ROWS caps procs at 2000 but counts all", len(a["procs"]) == 2000 and a["counts"]["processes"] == len(PROCS) + 2100)
    h.close()

# ---- (a) live /proc -----------------------------------------------------------------------------

me = os.getpid()
rs = Helper([RS_BIN], {"ISLA_PERF_SHELL_PID": str(me)})
py = Helper([sys.executable, PY_HELPER], {"ISLA_PERF_SHELL_PID": str(me)})

# protocol
e1 = rs.send_raw("not json")
e2 = rs.ask({"op": "sample", "seq": 7, "gpu": False})
check("live: stream survives bad line, seq echoed", e1["op"] == "error" and e2["op"] == "sample" and e2["seq"] == 7)
check("live: unknown op -> error with seq", rs.ask({"op": "nope", "seq": 9}) == {"op": "error", "error": "unknown op", "seq": 9})
check("live: non-object request -> error", rs.send_raw("[1,2]")["op"] == "error" and rs.send_raw("")["op"] == "error")
check("live: unicode/escapes in query survive", rs.ask({"op": "sample", "gpu": False, "query": "é\\\"😀", "seq": 1})["procs"] == [])
check("live: no seq -> no seq field", "seq" not in rs.ask({"op": "sample", "gpu": False}))

# shape equality against the Python helper
rs_shape, py_shape = None, None
for i in range(3):
    req = {"op": "sample", "gpu": True, "sort": "cpu", "desc": True, "scope": "kernel", "selected": f"{me}:{ps.parse_pid_stat(open(f'/proc/{me}/stat').read())['start']}"}
    ra, pa = rs.ask(req), py.ask(req)
    rs_shape, py_shape = merge(rs_shape, shape(ra)), merge(py_shape, shape(pa))
    time.sleep(0.4)
diffs = compat(rs_shape, py_shape)
check("live: sample key set and value types equal Python's", not diffs, diffs[:5])
check("live: float fields are floats, int fields ints (same as Python)",
      isinstance(ra["cpu"]["total"], float) and isinstance(ra["mem"]["used"], int) and isinstance(ra["procs"][0]["started"], float)
      and isinstance(ra["counts"]["threads"], int) and isinstance(ra["sampler"]["rss"], int) and isinstance(ra["cpu"]["running"], int)
      and isinstance(ra["procs"][0]["cpu"], (float, type(None))))
st = ps.parse_pid_stat(open(f"/proc/{me}/stat").read())
mine_key = f"{me}:{st['start']}"
check("live: shell = this test, alive", ra["shell"]["alive"] and ra["shell"]["pid"] == me and ra["shell"]["key"] == mine_key)
vm = [l for l in open("/proc/self/status") if False]
rpid = rs.p.pid
rss_status = int([l for l in open(f"/proc/{rpid}/status") if l.startswith("VmRSS:")][0].split()[1]) * 1024
rs_rep = rs.ask({"op": "sample", "gpu": False})["sampler"]["rss"]
check("live: sampler.rss is the helper's own RSS", abs(rs_rep - rss_status) < 1 << 20, (rs_rep, rss_status))

# scopes / sorts / selection on the live system
r_all = rs.ask({"op": "sample", "gpu": False, "scope": "all", "sort": "pid", "desc": False})
r_ker = rs.ask({"op": "sample", "gpu": False, "scope": "kernel", "sort": "pid", "desc": False})
r_min = rs.ask({"op": "sample", "gpu": False, "scope": "mine", "sort": "pid", "desc": False})
check("live: scope kernel is a superset with kernel threads", len(r_ker["procs"]) > len(r_all["procs"]) and any(r["kthread"] for r in r_ker["procs"]))
check("live: scope all hides kernel threads", not any(r["kthread"] for r in r_all["procs"]))
check("live: scope mine = mine only", r_min["procs"] and all(r["mine"] for r in r_min["procs"]))
check("live: keys unique, pid sort ascending", len({r["key"] for r in r_all["procs"]}) == len(r_all["procs"])
      and [r["pid"] for r in r_all["procs"]] == sorted(r["pid"] for r in r_all["procs"]))
for key in ("cpu", "mem", "name", "user"):
    for desc in (True, False):
        a = rs.ask({"op": "sample", "gpu": False, "scope": "kernel", "sort": key, "desc": desc})["procs"]
        exp = [r["pid"] for r in ps.sort_rows(a, key, desc)]
        check(f"live: sort={key} desc={desc} is in sort_rows order", [r["pid"] for r in a] == exp)
hidden = rs.ask({"op": "sample", "gpu": False, "query": "zz-no-such-process-zz", "selected": mine_key})
check("live: selection hidden by the filter is still reported", hidden["procs"] == [] and hidden["selectedKey"] == mine_key and hidden["selected"]["pid"] == me)
check("live: selected gone -> null", rs.ask({"op": "sample", "gpu": False, "selected": f"{me}:1"})["selected"] is None)
check("live: no selection -> no selected field", "selected" not in r_all)

# inspect on our own pid
ins = rs.ask({"op": "inspect", "key": mine_key, "seq": 4})
pins = py.ask({"op": "inspect", "key": mine_key, "seq": 4})
check("live: inspect own pid has the Python field set and types", list(ins) == list(pins) and not compat(shape(ins), shape(pins))
      and ins["exe"] == os.path.realpath(sys.executable) or ins["exe"] == pins["exe"])
check("live: inspect values (cwd, ppid, cgroup, fds)", ins["cwd"] == os.getcwd() and ins["ppid"] == os.getppid() and ins["cgroup"] == pins["cgroup"]
      and ins["fds"] > 0 and ins["parent"] == pins["parent"] and ins["cmd"] == pins["cmd"])
check("live: inspect stale start -> gone", rs.ask({"op": "inspect", "key": f"{me}:1"})["error"] == "gone")

# signal safety on a disposable child
child = subprocess.Popen(["sleep", "60"])
time.sleep(0.05)
start = ps.parse_pid_stat(open(f"/proc/{child.pid}/stat").read())["start"]
sig = lambda key, s: rs.ask({"op": "signal", "key": key, "sig": s, "seq": 5})
check("live: signal wrong start time -> gone", sig(f"{child.pid}:{start + 1}", "TERM") == {"op": "signal", "key": f"{child.pid}:{start + 1}", "ok": False, "error": "gone", "seq": 5})
check("live: signal pid 1 -> invalid", sig("1:1", "TERM")["error"] == "invalid" and sig("0:1", "KILL")["error"] == "invalid" and sig("-3:1", "TERM")["error"] == "invalid")
check("live: signal bad sig -> invalid", sig(f"{child.pid}:{start}", "HUP")["error"] == "invalid" and sig(f"{child.pid}:{start}", "")["error"] == "invalid")
check("live: signal malformed key -> invalid", sig("abc", "TERM")["error"] == "invalid" and sig("12", "TERM")["error"] == "invalid")
check("live: bad signal did not kill the child", child.poll() is None)
r = sig(f"{child.pid}:{start}", "TERM")
child.wait(timeout=3)
check("live: TERM disposable child", r == {"op": "signal", "key": f"{child.pid}:{start}", "ok": True, "sig": "TERM", "seq": 5} and child.returncode == -15, r)
check("live: repeat on vanished process -> gone", sig(f"{child.pid}:{start}", "TERM")["error"] == "gone")
child = subprocess.Popen(["sleep", "60"])
time.sleep(0.05)
start = ps.parse_pid_stat(open(f"/proc/{child.pid}/stat").read())["start"]
check("live: KILL disposable child", sig(f"{child.pid}:{start}", "KILL")["ok"] is True and child.wait(timeout=3) == -9)
if os.geteuid() != 0:
    target = None
    for pid in os.listdir("/proc"):
        if pid.isdigit() and int(pid) > 2:
            try:
                if os.stat(f"/proc/{pid}").st_uid == 0:
                    t = ps.parse_pid_stat(open(f"/proc/{pid}/stat").read())
                    if not (t["flags"] & 0x00200000) and t["ppid"] != 2:
                        target = t
                        break
            except (OSError, ValueError):
                pass
    if target:
        check("live: other user's process -> permission", sig(f"{target['pid']}:{target['start']}", "TERM")["error"] == "permission")

# die_with_parent + exit on stdin close
check("live: helper exits 0 when stdin closes", rs.close() == 0)
py.close()

# die_with_parent: kill the intermediate parent, the helper must follow
mid = subprocess.Popen(["sh", "-c", f"exec 3<&0; {RS_BIN} <&3 & echo $!; wait"], stdout=subprocess.PIPE, stdin=subprocess.PIPE, text=True)
hp = int(mid.stdout.readline())
time.sleep(0.2)
alive_before = os.path.exists(f"/proc/{hp}")
mid.kill()
mid.wait()
time.sleep(0.3)
gone = not os.path.exists(f"/proc/{hp}") or open(f"/proc/{hp}/stat").read().split(") ")[-1][0] == "Z"
check("live: helper dies with its parent (PDEATHSIG)", alive_before and gone)

print(f"\n{len(failures)} failed" if failures else "\nALL PASS")
sys.exit(1 if failures else 0)
