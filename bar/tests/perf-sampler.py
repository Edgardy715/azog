#!/usr/bin/env python3
"""Fixture tests for bar/services/perf_sampler.py (Performance Center telemetry).

Run: python bar/tests/perf-sampler.py
Termination is tested only on a disposable `sleep` child started by this test.
"""
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
SPEC = importlib.util.spec_from_file_location("perf_sampler", os.path.join(HERE, "..", "services", "perf_sampler.py"))
ps = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ps)

failures = []


def check(name, cond, detail=""):
    print(("PASS " if cond else "FAIL ") + name + (f"  ({detail})" if detail and not cond else ""))
    if not cond:
        failures.append(name)


def near(a, b, eps=1e-6):
    return a is not None and abs(a - b) < eps


STAT_A = """cpu  100 0 100 700 100 0 0 0 0 0
cpu0 50 0 50 350 50 0 0 0 0 0
cpu1 50 0 50 350 50 0 0 0 0 0
ctxt 10
btime 1700000000
procs_running 2
"""
STAT_B = """cpu  200 0 200 1300 300 0 0 0 0 0
cpu0 150 0 50 650 150 0 0 0 0 0
cpu1 50 0 150 650 150 0 0 0 0 0
btime 1700000000
"""

# CPU deltas
a, ea = ps.parse_stat(STAT_A)
b, _ = ps.parse_stat(STAT_B)
check("parse_stat totals", a["cpu"] == (1000, 800) and ea["btime"] == 1700000000 and ea["procs_running"] == 2)
# total: dt=1000, didle=(1300+300)-(700+100)=800 -> 20 % busy
check("cpu total delta", near(ps.cpu_percent(a["cpu"], b["cpu"]), 20.0), ps.cpu_percent(a["cpu"], b["cpu"]))
check("cpu per-core delta", near(ps.cpu_percent(a["cpu0"], b["cpu0"]), 20.0) and near(ps.cpu_percent(a["cpu1"], b["cpu1"]), 20.0))
check("cpu first sample is None", ps.cpu_percent(None, b["cpu"]) is None)
check("cpu counter reset is None", ps.cpu_percent(b["cpu"], a["cpu"]) is None)
check("cpu no elapsed jiffies is None", ps.cpu_percent(a["cpu"], a["cpu"]) is None)
check("cpu idle jump beyond total is None", ps.cpu_percent((100, 10), (200, 150)) is None)
check("cpu hotplugged core is None", ps.cpu_percent(None, (5, 1)) is None)

# Memory semantics: cache is not "used"
MEM = """MemTotal:       16000000 kB
MemFree:         1000000 kB
MemAvailable:    9000000 kB
Buffers:          500000 kB
Cached:          6000000 kB
SReclaimable:     700000 kB
Shmem:            200000 kB
SwapTotal:       8000000 kB
SwapFree:        7000000 kB
"""
m = ps.memory(ps.parse_meminfo(MEM))
check("mem used = total - available", m["used"] == 7000000 * 1024)
check("mem cache = buffers+cached+sreclaimable-shmem", m["cache"] == 7000000 * 1024)
check("swap used", m["swapUsed"] == 1000000 * 1024)
check("mem without MemAvailable is None", ps.memory(ps.parse_meminfo("MemTotal: 10 kB\n")) is None)

# Throughput
check("rate bytes/s", near(ps.rate(1000, 3000, 2.0), 1000.0))
check("rate counter reset is None", ps.rate(5000, 10, 1.0) is None)
check("rate first sample is None", ps.rate(None, 10, 1.0) is None)
check("rate zero dt is None", ps.rate(1, 10, 0) is None)
NETDEV = """Inter-|   Receive |  Transmit
 face |bytes packets errs drop fifo frame compressed multicast|bytes packets errs drop fifo colls carrier compressed
    lo: 100 1 0 0 0 0 0 0 100 1 0 0 0 0 0 0
enp3s0: 834272404 570423 0 0 0 0 0 452 20488940 116028 0 0 0 0 0 0
"""
n = ps.parse_netdev(NETDEV)
check("parse_netdev rx/tx columns", n["enp3s0"] == (834272404, 20488940) and n["lo"] == (100, 100))
DISK = "   8       0 sda 100 0 2000 50 30 0 800 20 0 400 70 0 0 0 0\n 259       0 nvme0n1 1 0 8 0 0 0 0 0 0 0 0\n"
d = ps.parse_diskstats(DISK)
check("diskstats sectors are 512 B", d["sda"] == (2000 * 512, 800 * 512, 400))

# Process stat parsing with hostile comm
STAT_PID = "4242 (we ird) (x) S 1 4242 4242 0 -1 4194560 10 0 0 0 30 12 0 0 20 0 3 0 5555 1000 250 18446744073709551615"
p = ps.parse_pid_stat(STAT_PID)
check("pid stat comm with ') ('", p["comm"] == "we ird) (x" and p["state"] == "S" and p["ppid"] == 1)
check("pid stat ticks/threads/start/rss", p["ticks"] == 42 and p["threads"] == 3 and p["start"] == 5555 and p["rss"] == 250 * ps.PAGE)

# Process CPU normalization: share of the whole machine
check("proc cpu = dticks / dtotal", near(ps.proc_cpu(100, 150, 1000), 5.0))
check("proc cpu first sight is None", ps.proc_cpu(None, 150, 1000) is None)
check("proc cpu ticks reset is None", ps.proc_cpu(200, 150, 1000) is None)
check("proc cpu capped at 100", ps.proc_cpu(0, 5000, 1000) == 100.0)

# Sorting / filtering
rows = [
    {"pid": 3, "name": "b", "user": "u", "cmd": "/usr/bin/b", "cpu": 10.1, "mem": 5 << 20},
    {"pid": 1, "name": "a", "user": "u", "cmd": "/usr/bin/a", "cpu": 10.2, "mem": 9 << 20},
    {"pid": 2, "name": "C", "user": "root", "cmd": "", "cpu": None, "mem": 1 << 20},
]
s = ps.sort_rows(rows, "cpu", True)
check("cpu sort buckets noise, pid breaks ties", [r["pid"] for r in s] == [1, 3, 2], [r["pid"] for r in s])
check("cpu sort is stable across 0.1 % jitter",
      [r["pid"] for r in ps.sort_rows([dict(rows[0], cpu=10.24), dict(rows[1], cpu=10.11), rows[2]], "cpu", True)] == [1, 3, 2])
check("mem sort", [r["pid"] for r in ps.sort_rows(rows, "mem", True)] == [1, 3, 2])
check("name sort case-insensitive", [r["name"] for r in ps.sort_rows(rows, "name", False)] == ["a", "b", "C"])
check("filter by name/cmd/user/pid", ps.matches(rows[0], "bin/b") and ps.matches(rows[2], "ROOT") and ps.matches(rows[1], "1")
      and not ps.matches(rows[1], "zzz"))

# NVIDIA parsing, unsupported fields stay None
nv = ps.parse_nvidia("NVIDIA GeForce GTX 1660 Ti, 32, 430, 6144, 52, [N/A], 660, 2100\n")
check("nvidia parse", nv["util"] == 32 and nv["vramTotal"] == 6144 * (1 << 20) and nv["watts"] is None)
check("nvidia garbage -> error", "error" in ps.parse_nvidia("oops"))

# GPU that is runtime-suspended is never queried
with tempfile.TemporaryDirectory() as root:
    dev = os.path.join(root, "class/drm/card0/device")
    os.makedirs(os.path.join(dev, "power"))
    open(os.path.join(dev, "vendor"), "w").write("0x10de\n")
    open(os.path.join(dev, "power/runtime_status"), "w").write("suspended\n")
    old = ps.SYS
    ps.SYS = root
    try:
        smp = ps.Sampler(os.getpid())
        g = smp._gpus(True)
        check("suspended GPU reported asleep, no nvidia-smi spawned", g and g[0]["note"] == "asleep" and smp.gpu_proc is None
              and g[0]["util"] is None)
        check("missing hwmon -> no temperature, not zero", smp._temp("cpu") is None)
    finally:
        ps.SYS = old

# Live sampling on this machine: real values, not fabricated
smp = ps.Sampler(os.getpid())
first = smp.sample({"procs": True, "gpu": False})
time.sleep(0.5)
second = smp.sample({"procs": True, "gpu": False, "query": "", "scope": "all"})
check("first sample has no CPU %", first["cpu"]["total"] is None and all(c is None for c in first["cpu"]["cores"]))
check("second sample CPU % in [0,100]", second["cpu"]["total"] is not None and 0 <= second["cpu"]["total"] <= 100)
check("process keys unique", len({r["key"] for r in second["procs"]}) == len(second["procs"]))
check("kernel threads hidden in 'all' scope", not any(r["kthread"] for r in second["procs"]))
check("shell tree found (this test)", second["shell"]["alive"] and second["shell"]["pid"] == os.getpid())
me = next(r for r in second["procs"] if r["pid"] == os.getpid())
third = smp.sample({"procs": True, "gpu": False, "scope": "all", "query": "zz-no-such-process-zz", "selected": me["key"]})
check("selection hidden by the filter is still reported alive", third["procs"] == []
      and third["selectedKey"] == me["key"] and third["selected"] and third["selected"]["pid"] == os.getpid())
gone = smp.sample({"procs": True, "gpu": False, "selected": f"{os.getpid()}:1"})
check("selection that no longer exists is reported as None", gone["selected"] is None)
check("no selection, no selected field", "selected" not in second)

# Safe termination on a disposable process
child = subprocess.Popen(["sleep", "60"])
time.sleep(0.05)
start = ps.parse_pid_stat(open(f"/proc/{child.pid}/stat").read())["start"]
check("signal refuses reused pid (wrong start time)", ps.send_signal(f"{child.pid}:{start + 1}", "TERM")["error"] == "gone")
check("signal refuses pid 1 and bad signal", ps.send_signal("1:1", "TERM")["error"] == "invalid"
      and ps.send_signal(f"{child.pid}:{start}", "HUP")["error"] == "invalid")
check("signal refuses malformed key", ps.send_signal("abc", "TERM")["error"] == "invalid")
r = ps.send_signal(f"{child.pid}:{start}", "TERM")
child.wait(timeout=3)
check("TERM disposable child", r["ok"] and child.returncode == -15)
check("signal on vanished process -> gone", ps.send_signal(f"{child.pid}:{start}", "TERM")["error"] == "gone")
if os.geteuid() != 0:
    # A root-owned process > 1 (if any) must fail with permission, never escalate.
    target = None
    for pid in os.listdir("/proc"):
        if pid.isdigit() and int(pid) > 2:
            try:
                if os.stat(f"/proc/{pid}").st_uid == 0:
                    st = ps.parse_pid_stat(open(f"/proc/{pid}/stat").read())
                    if not (st["flags"] & 0x00200000) and st["ppid"] != 2:
                        target = st
                        break
            except (OSError, ValueError):
                pass
    if target:
        check("other user's process -> permission error", ps.send_signal(f"{target['pid']}:{target['start']}", "TERM")["error"] == "permission")

# Sensor limits come from the driver's own files; absent files mean no verdict.
with tempfile.TemporaryDirectory() as d:
    open(os.path.join(d, "temp1_input"), "w").write("71000\n")
    open(os.path.join(d, "temp1_max"), "w").write("80000\n")
    lim = ps.hwmon_limits(os.path.join(d, "temp1_input"))
    check("hwmon limits read max, missing crit is None", lim == {"high": 80.0, "crit": None}, lim)
    check("hwmon limits without sensor", ps.hwmon_limits(None) == {"high": None, "crit": None})
check("cpu model from cpuinfo", ps.cpu_model("processor\t: 0\nmodel name\t: AMD  Ryzen 7 5700X 8-Core\n") == "AMD Ryzen 7 5700X 8-Core")

# Stream protocol: bad lines answer an error and the stream survives
proc = subprocess.Popen([sys.executable, os.path.join(HERE, "..", "services", "perf_sampler.py")],
                        stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True,
                        env=dict(os.environ, ISLA_PERF_SHELL_PID=str(os.getpid())))
proc.stdin.write("not json\n" + json.dumps({"op": "sample", "seq": 7, "gpu": False}) + "\n")
proc.stdin.flush()
e1 = json.loads(proc.stdout.readline())
e2 = json.loads(proc.stdout.readline())
check("stream survives bad line", e1["op"] == "error" and e2["op"] == "sample" and e2["seq"] == 7)
check("sample carries system info", isinstance(e2["system"]["kernel"], str) and e2["system"]["uptime"] > 0)
check("sample carries since-boot totals or null", all(k in e2["disk"] for k in ("readTotal", "writeTotal"))
      and all(k in e2["net"] for k in ("rxTotal", "txTotal")))
check("cpu temp limits are reported or null", "tempHigh" in e2["cpu"] and "tempCrit" in e2["cpu"])
proc.stdin.close()
check("helper exits when stdin closes", proc.wait(timeout=3) == 0)

print(f"\n{len(failures)} failed" if failures else "\nALL PASS")
sys.exit(1 if failures else 0)
