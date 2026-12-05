#!/usr/bin/env python3
"""Azog performance sampler: one process, alive only while the Performance Center is open.

Reads procfs/sysfs on request and answers one JSON line per request line on stdin:
  {"op":"sample","procs":true,"gpu":true,"sort":"cpu","desc":true,"query":"","scope":"all"}
  {"op":"inspect","key":"<pid>:<starttime>"}
  {"op":"signal","key":"<pid>:<starttime>","sig":"TERM"|"KILL"}
Never samples on its own: the QML side paces requests and sends the next one only after the
previous answer, so a slow sample delays updates but never queues or blocks the UI.

Semantics (shared with the tests in bar/tests/perf-sampler.py):
  - CPU %: busy jiffies / all jiffies between two /proc/stat samples. A counter that goes
    backwards (suspend quirk, hotplug) yields None for that sample, never a negative or a spike.
  - Process CPU %: (utime+stime) delta over the delta of the aggregate "cpu" line, i.e. a share
    of the WHOLE machine (0-100 %, not 100 % per core). First sight of a process = None.
  - Process identity is "<pid>:<starttime>": a reused PID is a different process.
  - Memory used = MemTotal - MemAvailable (reclaimable cache is not "used").
  - Network: only interfaces backed by a device (/sys/class/net/X/device), so bridges, veth,
    tun and lo are not double-counted. Disk I/O: only whole physical disks (/sys/block/X/device),
    so partitions, dm, loop and zram are not added on top of the disk that carries them.
"""
import json
import os
import pwd
import queue
import signal
import shutil
import subprocess
import sys
import time
import threading

HZ = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
PROC = os.environ.get("ISLA_PERF_PROC", "/proc")
SYS = os.environ.get("ISLA_PERF_SYS", "/sys")
GPU_INTERVAL = 3.0
GPU_TIMEOUT = 2.0
FS_INTERVAL = 10.0
MAX_ROWS = 2000


def read(path):
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        return f.read()


def read_int(path):
    try:
        return int(read(path).strip())
    except (OSError, ValueError):
        return None


# ---- pure parsers / deltas (tested with fixtures) ------------------------------------------

def parse_stat(text):
    """/proc/stat -> {"cpu": (total, idle), "cpu0": ...}, plus ctxt/procs_running."""
    cpus, extra = {}, {}
    for line in text.splitlines():
        parts = line.split()
        if not parts:
            continue
        if parts[0].startswith("cpu"):
            vals = [int(v) for v in parts[1:9]] + [0] * max(0, 8 - len(parts[1:9]))
            # user nice system idle iowait irq softirq steal; guest is already inside user.
            total = sum(vals[:8])
            idle = vals[3] + vals[4]
            cpus[parts[0]] = (total, idle)
        elif parts[0] in ("ctxt", "procs_running", "procs_blocked", "btime"):
            extra[parts[0]] = int(parts[1])
    return cpus, extra


def cpu_percent(prev, cur):
    """Busy share between two (total, idle) samples; None on reset or no elapsed time."""
    if prev is None or cur is None:
        return None
    dt, di = cur[0] - prev[0], cur[1] - prev[1]
    if dt <= 0 or di < 0 or di > dt:
        return None
    return 100.0 * (dt - di) / dt


def parse_meminfo(text):
    info = {}
    for line in text.splitlines():
        key, _, rest = line.partition(":")
        fields = rest.split()
        if fields:
            try:
                info[key] = int(fields[0]) * 1024
            except ValueError:
                pass
    return info


def memory(info):
    total = info.get("MemTotal")
    avail = info.get("MemAvailable")
    if not total or avail is None:
        return None
    cache = info.get("Buffers", 0) + info.get("Cached", 0) + info.get("SReclaimable", 0) - info.get("Shmem", 0)
    swap_total = info.get("SwapTotal", 0)
    return {
        "total": total, "available": avail, "used": max(0, total - avail),
        "cache": max(0, cache), "free": info.get("MemFree", 0),
        "swapTotal": swap_total, "swapUsed": max(0, swap_total - info.get("SwapFree", 0)),
    }


def parse_netdev(text):
    out = {}
    for line in text.splitlines()[2:]:
        name, _, rest = line.partition(":")
        f = rest.split()
        if len(f) >= 9:
            out[name.strip()] = (int(f[0]), int(f[8]))
    return out


def rate(prev, cur, dt):
    """Bytes/s from two cumulative counters; None on reset, missing sample or dt <= 0."""
    if prev is None or cur is None or dt <= 0 or cur < prev:
        return None
    return (cur - prev) / dt


def hwmon_limits(input_path):
    """Thresholds the sensor itself reports for `.../tempN_input` (tempN_max, tempN_crit), in °C.
    None when the driver exposes none: the UI then shows the reading without a verdict."""
    out = {}
    base = input_path[:-len("_input")] if input_path and input_path.endswith("_input") else None
    for key, suffix in (("high", "_max"), ("crit", "_crit")):
        v = read_int(base + suffix) if base else None
        out[key] = v / 1000.0 if v else None
    return out


def cpu_model(text):
    for line in text.splitlines():
        k, _, v = line.partition(":")
        if k.strip() in ("model name", "Hardware", "cpu model"):
            return " ".join(v.split())
    return ""


def parse_diskstats(text):
    out = {}
    for line in text.splitlines():
        f = line.split()
        if len(f) >= 14:
            # sectors are always 512 bytes in diskstats, whatever the device sector size.
            out[f[2]] = (int(f[5]) * 512, int(f[9]) * 512, int(f[12]))
    return out


def parse_pid_stat(text):
    """/proc/<pid>/stat -> dict, robust to spaces and parentheses in comm."""
    lp, rp = text.index("("), text.rindex(")")
    comm = text[lp + 1:rp]
    f = text[rp + 2:].split()
    return {
        "pid": int(text[:lp]), "comm": comm, "state": f[0], "ppid": int(f[1]),
        "flags": int(f[6]), "ticks": int(f[11]) + int(f[12]), "threads": int(f[17]),
        "start": int(f[19]), "rss": int(f[21]) * PAGE,
    }


def proc_cpu(prev_ticks, ticks, d_total_jiffies):
    if prev_ticks is None or d_total_jiffies is None or d_total_jiffies <= 0 or ticks < prev_ticks:
        return None
    return min(100.0, 100.0 * (ticks - prev_ticks) / d_total_jiffies)


def sort_rows(rows, key, desc):
    # Coarse buckets keep rows from swapping on noise; pid breaks ties deterministically.
    if key == "cpu":
        k = lambda r: (round((r["cpu"] or 0) * 2) / 2, -r["pid"] if desc else r["pid"])
    elif key == "mem":
        k = lambda r: (r["mem"] >> 20, -r["pid"] if desc else r["pid"])
    elif key == "name":
        k = lambda r: (r["name"].lower(), r["pid"])
    elif key == "user":
        k = lambda r: (r["user"].lower(), r["pid"])
    else:
        k = lambda r: r["pid"]
    return sorted(rows, key=k, reverse=desc)


def matches(row, query):
    if not query:
        return True
    q = query.lower()
    return q in row["name"].lower() or q in row["cmd"].lower() or q in row["user"].lower() or q == str(row["pid"])


# ---- sampler ------------------------------------------------------------------------------

class GpuProbe:
    """Own and reap one bounded probe, even while stdin is idle."""
    def __init__(self):
        self.done = queue.Queue()
        self.stop = threading.Event()
        self.worker = threading.Thread(target=self._run, daemon=True)
        self.worker.start()

    def _run(self):
        try:
            # The exec wrapper installs PDEATHSIG without preexec_fn in a threaded parent.
            with subprocess.Popen(
                    [sys.executable, os.path.abspath(__file__), "--gpu-probe", str(os.getpid())],
                    stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                    text=True) as child:
                deadline = time.monotonic() + GPU_TIMEOUT
                while child.poll() is None and time.monotonic() < deadline and not self.stop.wait(.02):
                    pass
                if child.poll() is None:
                    child.kill()
                out, _ = child.communicate()
                self.done.put(parse_nvidia(out) if child.returncode == 0 and out else {"error": "nvidia-smi failed"})
        except OSError:
            self.done.put({"error": "nvidia-smi failed"})

    def close(self):
        self.stop.set()
        self.worker.join()


class Sampler:
    def __init__(self, shell_pid):
        self.shell_pid = shell_pid
        self.uid = os.getuid()
        self.prev_cpu = None
        self.prev_t = None
        self.prev_net = {}
        self.prev_disk = {}
        self.prev_ticks = {}
        self.prev_census_total = None
        self.prev_shell_ticks = (None, None)
        self.cmd_cache = {}
        self.users = {}
        self.self_times = None
        self.fs_cache, self.fs_at = [], 0.0
        self.gpu_cache, self.gpu_at, self.gpu_proc = {}, 0.0, None
        self.hwmon = self._scan_hwmon()
        self.cpu_limits = hwmon_limits(self.hwmon.get("cpu"))
        try:
            model = cpu_model(read(f"{PROC}/cpuinfo"))
        except OSError:
            model = ""
        self.system = {"cpuModel": model, "kernel": os.uname().release}
        self.cpu_count = os.cpu_count() or 1
        self.btime = parse_stat(read(f"{PROC}/stat"))[1].get("btime", 0)

    # -- sensors
    def _scan_hwmon(self):
        found = {}
        base = f"{SYS}/class/hwmon"
        try:
            names = sorted(os.listdir(base))
        except OSError:
            return found
        for h in names:
            path = f"{base}/{h}"
            try:
                name = read(f"{path}/name").strip()
            except OSError:
                continue
            labels = {}
            for fn in os.listdir(path):
                if fn.startswith("temp") and fn.endswith("_input"):
                    idx = fn[4:-6]
                    try:
                        labels[read(f"{path}/temp{idx}_label").strip()] = f"{path}/{fn}"
                    except OSError:
                        labels[f"temp{idx}"] = f"{path}/{fn}"
            if name == "coretemp":
                found["cpu"] = labels.get("Package id 0") or next(iter(labels.values()), None)
            elif name in ("k10temp", "zenpower") and "cpu" not in found:
                found["cpu"] = labels.get("Tctl") or labels.get("Tdie") or next(iter(labels.values()), None)
            elif name == "nvme" and "disk" not in found:
                found["disk"] = labels.get("Composite") or next(iter(labels.values()), None)
        return {k: v for k, v in found.items() if v}

    def _temp(self, key):
        path = self.hwmon.get(key)
        if not path:
            return None
        v = read_int(path)
        return v / 1000.0 if v is not None else None

    def _cpu_freq(self):
        vals = []
        for i in range(self.cpu_count):
            v = read_int(f"{SYS}/devices/system/cpu/cpu{i}/cpufreq/scaling_cur_freq")
            if v:
                vals.append(v)
        return (sum(vals) / len(vals) / 1000.0, max(vals) / 1000.0) if vals else (None, None)

    # -- GPU: never wakes a runtime-suspended device; NVIDIA is queried asynchronously.
    def _gpus(self, want):
        now = time.monotonic()
        if self.gpu_proc is not None:
            try:
                self.gpu_cache["nvidia"] = self.gpu_proc.done.get_nowait()
            except queue.Empty:
                pass
            else:
                self.gpu_proc.close()
                self.gpu_proc = None
        result = []
        base = f"{SYS}/class/drm"
        try:
            cards = sorted(c for c in os.listdir(base) if c.startswith("card") and "-" not in c)
        except OSError:
            return result
        for card in cards:
            dev = f"{base}/{card}/device"
            vendor = (read(f"{dev}/vendor").strip() if os.path.exists(f"{dev}/vendor") else "")
            power = (read(f"{dev}/power/runtime_status").strip() if os.path.exists(f"{dev}/power/runtime_status") else "active")
            g = {"card": card, "vendor": {"0x10de": "NVIDIA", "0x1002": "AMD", "0x8086": "Intel"}.get(vendor, vendor),
                 "power": power, "util": None, "vramUsed": None, "vramTotal": None, "temp": None, "watts": None,
                 "freq": None, "freqMax": None, "name": "", "note": ""}
            if power != "active":
                g["note"] = "asleep"
            elif vendor == "0x10de":
                if not shutil.which("nvidia-smi"):
                    g["note"] = "unsupported"
                else:
                    if want and self.gpu_proc is None and now - self.gpu_at >= GPU_INTERVAL:
                        self.gpu_at = now
                        self.gpu_proc = GpuProbe()
                    n = self.gpu_cache.get("nvidia")
                    if n is None:
                        g["note"] = "pending"
                    elif "error" in n:
                        g["note"] = "error"
                    else:
                        g.update(n)
            elif vendor == "0x1002":
                g["util"] = read_int(f"{dev}/gpu_busy_percent")
                used, total = read_int(f"{dev}/mem_info_vram_used"), read_int(f"{dev}/mem_info_vram_total")
                g["vramUsed"], g["vramTotal"] = used, total
                for h in (os.listdir(f"{dev}/hwmon") if os.path.isdir(f"{dev}/hwmon") else []):
                    t = read_int(f"{dev}/hwmon/{h}/temp1_input")
                    p = read_int(f"{dev}/hwmon/{h}/power1_average")
                    g["temp"] = t / 1000.0 if t is not None else None
                    g["watts"] = p / 1e6 if p is not None else None
            elif vendor == "0x8086":
                g["freq"] = read_int(f"{base}/{card}/gt_act_freq_mhz")
                g["freqMax"] = read_int(f"{base}/{card}/gt_max_freq_mhz")
                g["note"] = "busy-unsupported"  # engine busy needs perf counters (root or CAP_PERFMON)
            result.append(g)
        return result

    def _filesystems(self):
        now = time.monotonic()
        if self.fs_cache and now - self.fs_at < FS_INTERVAL:
            return self.fs_cache
        seen, out = set(), []
        try:
            mounts = read(f"{PROC}/self/mounts").splitlines()
        except OSError:
            mounts = []
        for line in mounts:
            f = line.split()
            if len(f) < 3 or not f[0].startswith("/dev/") or f[2] in ("squashfs", "iso9660"):
                continue
            # One row per block device: btrfs subvolumes of one disk would otherwise repeat it.
            if f[0] in seen:
                continue
            mnt = f[1].replace("\\040", " ")
            try:
                v = os.statvfs(mnt)
            except OSError:
                continue
            seen.add(f[0])
            total = v.f_blocks * v.f_frsize
            if total <= 0:
                continue
            out.append({"mount": mnt, "device": f[0], "fs": f[2], "total": total,
                        "used": (v.f_blocks - v.f_bfree) * v.f_frsize, "available": v.f_bavail * v.f_frsize})
        self.fs_cache, self.fs_at = out, now
        return out

    def _user(self, uid):
        name = self.users.get(uid)
        if name is None:
            try:
                name = pwd.getpwuid(uid).pw_name
            except KeyError:
                name = str(uid)
            self.users[uid] = name
        return name

    def _cmd(self, key, pid, comm):
        cached = self.cmd_cache.get(key)
        if cached is not None:
            return cached
        try:
            raw = read(f"{PROC}/{pid}/cmdline").rstrip("\0")
        except OSError:
            raw = ""
        args = raw.split("\0") if raw else []
        name = comm
        if args:
            # Prefer the real program name when comm (15 chars) truncates it.
            # Some programs (Electron) rewrite argv into one space-joined string.
            base = os.path.basename(args[0].split(" ")[0])
            if base.startswith(comm) or (len(comm) == 15 and base.startswith(comm[:15])):
                name = base
        cached = (name, " ".join(args)[:400])
        self.cmd_cache[key] = cached
        return cached

    # -- one telemetry sample
    def sample(self, req):
        t0 = time.perf_counter()
        now = time.monotonic()
        dt = now - self.prev_t if self.prev_t is not None else 0
        cpus, extra = parse_stat(read(f"{PROC}/stat"))
        prev = self.prev_cpu or {}
        d_total = cpus["cpu"][0] - prev["cpu"][0] if "cpu" in prev else None
        cores = [cpu_percent(prev.get(f"cpu{i}"), cpus.get(f"cpu{i}")) for i in range(len(cpus) - 1)]
        freq, freq_max = self._cpu_freq()
        try:
            load = [float(x) for x in read(f"{PROC}/loadavg").split()[:3]]
        except OSError:
            load = None
        cpu = {"total": cpu_percent(prev.get("cpu"), cpus.get("cpu")), "cores": cores, "freq": freq,
               "freqMax": freq_max, "temp": self._temp("cpu"), "tempHigh": self.cpu_limits["high"],
               "tempCrit": self.cpu_limits["crit"], "load": load, "threads": len(cores),
               "running": extra.get("procs_running")}

        mem = memory(parse_meminfo(read(f"{PROC}/meminfo")))

        net_raw = {}
        try:
            net_raw = parse_netdev(read(f"{PROC}/net/dev"))
        except OSError:
            pass
        ifaces = []
        rx_sum = tx_sum = 0.0
        rx_ok = tx_ok = False
        for name, (rx, tx) in sorted(net_raw.items()):
            if not os.path.exists(f"{SYS}/class/net/{name}/device"):
                continue
            p = self.prev_net.get(name)
            r = rate(p[0] if p else None, rx, dt)
            w = rate(p[1] if p else None, tx, dt)
            try:
                oper = read(f"{SYS}/class/net/{name}/operstate").strip()
            except OSError:
                oper = "unknown"
            ifaces.append({"name": name, "rx": r, "tx": w, "up": oper == "up", "rxTotal": rx, "txTotal": tx})
            if r is not None:
                rx_sum += r; rx_ok = True
            if w is not None:
                tx_sum += w; tx_ok = True
        self.prev_net = net_raw
        net = {"rx": rx_sum if rx_ok else None, "tx": tx_sum if tx_ok else None, "interfaces": ifaces,
               "rxTotal": sum(i["rxTotal"] for i in ifaces) if ifaces else None,
               "txTotal": sum(i["txTotal"] for i in ifaces) if ifaces else None}

        disk_raw = {}
        try:
            disk_raw = parse_diskstats(read(f"{PROC}/diskstats"))
        except OSError:
            pass
        disks = []
        read_total = write_total = None
        for name, (rd, wr, busy_ms) in sorted(disk_raw.items()):
            if not os.path.exists(f"{SYS}/block/{name}/device"):
                continue
            read_total = (read_total or 0) + rd
            write_total = (write_total or 0) + wr
            p = self.prev_disk.get(name)
            busy = rate(p[2] if p else None, busy_ms, dt)
            model = ""
            try:
                model = read(f"{SYS}/block/{name}/device/model").strip()
            except OSError:
                pass
            disks.append({"name": name, "model": model, "read": rate(p[0] if p else None, rd, dt),
                          "write": rate(p[1] if p else None, wr, dt),
                          "busy": min(100.0, busy / 10.0) if busy is not None else None})
        self.prev_disk = disk_raw
        def total(key):
            vals = [d[key] for d in disks if d[key] is not None]
            return sum(vals) if vals else None
        disk = {"read": total("read"), "write": total("write"), "devices": disks,
                "readTotal": read_total, "writeTotal": write_total,
                "filesystems": self._filesystems(), "temp": self._temp("disk")}

        want_procs = req.get("procs", True)
        summary_only = not want_procs and req.get("summaryOnly", False)
        rows, shell_rows, ancestors, n_threads = self._processes(cpus["cpu"][0], d_total, summary_only)
        self.prev_cpu, self.prev_t = cpus, now

        out = {"op": "sample", "t": time.time(), "dt": dt, "cpu": cpu, "mem": mem, "net": net, "disk": disk,
               "gpus": self._gpus(bool(req.get("gpu", True))),
               "system": dict(self.system, uptime=self._uptime()),
               "counts": None if summary_only else {"processes": len(rows), "threads": n_threads}}
        if want_procs:
            scope = req.get("scope", "all")
            q = str(req.get("query", ""))[:120]
            # scope: "mine" = this user's programs, "all" = every user's programs, "kernel" = + kernel threads.
            vis = [r for r in rows if (scope != "mine" or r["mine"]) and (scope == "kernel" or not r["kthread"])
                   and matches(r, q)]
            vis = sort_rows(vis, req.get("sort", "cpu"), bool(req.get("desc", True)))[:MAX_ROWS]
            out["procs"] = vis
            # The selection may be hidden by the filter or the row cap; report it on its own so the
            # interface can tell "filtered out" from "gone" (None = no such process any more).
            sel = str(req.get("selected", ""))
            if sel:
                out["selectedKey"] = sel
                out["selected"] = next((r for r in rows if r["key"] == sel), None)
        out["shell"] = self._shell(shell_rows, ancestors, summary_only)
        # Own cost of this sampler: CPU over wall time since the previous sample, and this sample's latency.
        tm = os.times()
        mine = tm.user + tm.system
        out["sampler"] = {"cpu": (100.0 * (mine - self.self_times[0]) / max(1e-6, now - self.self_times[1]) / self.cpu_count)
                          if self.self_times else None,
                          "ms": (time.perf_counter() - t0) * 1000.0, "rss": self._rss_self()}
        self.self_times = (mine, now)
        return out

    def _uptime(self):
        try:
            return float(read(f"{PROC}/uptime").split()[0])
        except (OSError, ValueError, IndexError):
            return None

    def _rss_self(self):
        try:
            return parse_pid_stat(read(f"{PROC}/self/stat"))["rss"]
        except (OSError, ValueError):
            return None

    def _processes(self, total, d_total, summary_only):
        rows, by_pid, ticks = [], {}, {}
        n_threads = 0
        # Other PIDs use the interval since the previous complete census.
        census_delta = None if self.prev_census_total is None else total - self.prev_census_total
        prev_shell_key, prev_shell_ticks = self.prev_shell_ticks
        self.prev_shell_ticks = (None, None)
        if summary_only:
            pids = [str(self.shell_pid)]
        else:
            try:
                pids = [p for p in os.listdir(PROC) if p.isdigit()]
            except OSError:
                pids = []
        for p in pids:
            try:
                st = parse_pid_stat(read(f"{PROC}/{p}/stat"))
                uid = os.stat(f"{PROC}/{p}").st_uid
            except (OSError, ValueError, IndexError):
                continue  # vanished between listdir and read, or unreadable
            key = f"{st['pid']}:{st['start']}"
            if not summary_only:
                ticks[key] = st["ticks"]
            if st["pid"] == self.shell_pid:
                self.prev_shell_ticks = (key, st["ticks"])
                cpu = proc_cpu(prev_shell_ticks if key == prev_shell_key else None, st["ticks"], d_total)
            else:
                cpu = proc_cpu(self.prev_ticks.get(key), st["ticks"], census_delta)
            kthread = bool(st["flags"] & 0x00200000) or st["pid"] == 2 or st["ppid"] == 2
            name, cmd = (st["comm"], "") if kthread else self._cmd(key, p, st["comm"])
            row = {"key": key, "pid": st["pid"], "ppid": st["ppid"], "name": name, "cmd": cmd,
                   "user": self._user(uid), "mine": uid == self.uid, "kthread": kthread, "state": st["state"],
                   "cpu": cpu, "mem": st["rss"],
                   "threads": st["threads"], "started": self.btime + st["start"] / HZ}
            n_threads += st["threads"]
            rows.append(row)
            by_pid[st["pid"]] = row
        if summary_only:
            return rows, rows, [], n_threads
        self.prev_census_total = total
        self.prev_ticks = ticks
        # PID-reuse safe caches: drop entries of processes that are gone.
        if len(self.cmd_cache) > len(ticks) * 2 + 64:
            self.cmd_cache = {k: v for k, v in self.cmd_cache.items() if k in ticks}
        children_of = {}
        for r in rows:
            children_of.setdefault(r["ppid"], []).append(r)
        ancestors, cur = [], by_pid.get(self.shell_pid)
        while cur and cur["ppid"] > 0:
            cur = by_pid.get(cur["ppid"])
            if cur:
                ancestors.append(cur["key"])
        shell_rows = []
        if self.shell_pid in by_pid:
            stack = [by_pid[self.shell_pid]]
            while stack:
                r = stack.pop()
                shell_rows.append(r)
                stack.extend(children_of.get(r["pid"], []))
        return rows, shell_rows, ancestors, n_threads

    def _shell(self, shell_rows, ancestors, summary_only):
        if not shell_rows:
            return {"pid": self.shell_pid, "alive": False}
        main = shell_rows[0]
        pss = fds = None
        io = {}
        try:
            for line in read(f"{PROC}/{self.shell_pid}/smaps_rollup").splitlines():
                if line.startswith("Pss:"):
                    pss = int(line.split()[1]) * 1024
        except OSError:
            pass
        if not summary_only:
            try:
                fds = len(os.listdir(f"{PROC}/{self.shell_pid}/fd"))
            except OSError:
                pass
            try:
                for line in read(f"{PROC}/{self.shell_pid}/io").splitlines():
                    k, _, v = line.partition(":")
                    if k in ("read_bytes", "write_bytes"):
                        io[k] = int(v)
            except OSError:
                pass
        helpers = [r for r in shell_rows[1:]]
        total_cpu = [r["cpu"] for r in shell_rows if r["cpu"] is not None]
        return {"pid": self.shell_pid, "alive": True, "key": main["key"], "name": main["name"], "cmd": main["cmd"],
                "cpu": main["cpu"], "mem": main["mem"], "pss": pss, "threads": main["threads"], "fds": fds,
                "started": main["started"], "io": io or None, "helpers": helpers,
                "treeCpu": sum(total_cpu) if total_cpu else None, "treeMem": sum(r["mem"] for r in shell_rows),
                "ancestors": ancestors}

    def inspect(self, key):
        pid, start = parse_key(key)
        base = f"{PROC}/{pid}"
        try:
            st = parse_pid_stat(read(f"{base}/stat"))
        except (OSError, ValueError, IndexError):
            return {"op": "inspect", "key": key, "error": "gone"}
        if st["start"] != start:
            return {"op": "inspect", "key": key, "error": "gone"}
        def link(name):
            try:
                return os.readlink(f"{base}/{name}")
            except OSError:
                return None
        status = {}
        try:
            for line in read(f"{base}/status").splitlines():
                k, _, v = line.partition(":")
                if k in ("VmSwap", "VmHWM", "voluntary_ctxt_switches", "nonvoluntary_ctxt_switches"):
                    status[k] = int(v.split()[0]) * (1024 if k.startswith("Vm") else 1)
        except (OSError, ValueError):
            pass
        io = None
        try:
            io = {}
            for line in read(f"{base}/io").splitlines():
                k, _, v = line.partition(":")
                if k in ("read_bytes", "write_bytes"):
                    io[k] = int(v)
        except OSError:
            io = None  # other users' io needs ptrace rights
        try:
            cmd = read(f"{base}/cmdline").replace("\0", " ").strip()
        except OSError:
            cmd = ""
        try:
            fds = len(os.listdir(f"{base}/fd"))
        except OSError:
            fds = None
        cgroup = ""
        try:
            cgroup = read(f"{base}/cgroup").strip().split(":")[-1]
        except OSError:
            pass
        parent = ""
        try:
            parent = parse_pid_stat(read(f"{PROC}/{st['ppid']}/stat"))["comm"]
        except (OSError, ValueError, IndexError):
            pass
        return {"op": "inspect", "key": key, "cmd": cmd[:4000], "exe": link("exe"), "cwd": link("cwd"),
                "swap": status.get("VmSwap"), "peak": status.get("VmHWM"),
                "ctxVoluntary": status.get("voluntary_ctxt_switches"),
                "ctxInvoluntary": status.get("nonvoluntary_ctxt_switches"),
                "io": io, "fds": fds, "cgroup": cgroup, "parent": parent, "ppid": st["ppid"]}


def parse_nvidia(text):
    line = text.strip().splitlines()[0] if text.strip() else ""
    f = [x.strip() for x in line.split(",")]
    if len(f) < 8:
        return {"error": "unexpected output"}
    def num(x, scale=1.0):
        try:
            return float(x) * scale
        except ValueError:
            return None  # "[N/A]" / "[Not Supported]"
    return {"name": f[0], "util": num(f[1]), "vramUsed": num(f[2], 1 << 20), "vramTotal": num(f[3], 1 << 20),
            "temp": num(f[4]), "watts": num(f[5]), "freq": num(f[6]), "freqMax": num(f[7])}


def parse_key(key):
    pid, _, start = str(key).partition(":")
    return int(pid), int(start)


def send_signal(key, sig, proc_root=None):
    """Signal a process only if <pid>:<starttime> still names it (no PID-reuse kills)."""
    root = proc_root or PROC
    try:
        pid, start = parse_key(key)
    except ValueError:
        return {"op": "signal", "key": key, "ok": False, "error": "invalid"}
    if pid <= 1 or pid > 2147483647 or sig not in ("TERM", "KILL"):
        return {"op": "signal", "key": key, "ok": False, "error": "invalid"}
    fd = None
    try:
        # Pin the task before reading its identity: PID reuse cannot retarget the signal.
        if not hasattr(os, "pidfd_open") or not hasattr(signal, "pidfd_send_signal"):
            return {"op": "signal", "key": key, "ok": False, "error": "unsupported"}
        fd = os.pidfd_open(pid)
        try:
            cur = parse_pid_stat(read(f"{root}/{pid}/stat"))["start"]
        except (OSError, ValueError, IndexError):
            cur = None
        if cur != start:
            return {"op": "signal", "key": key, "ok": False, "error": "gone"}
        signal.pidfd_send_signal(fd, 15 if sig == "TERM" else 9)
    except ProcessLookupError:
        return {"op": "signal", "key": key, "ok": False, "error": "gone"}
    except PermissionError:
        return {"op": "signal", "key": key, "ok": False, "error": "permission"}
    except OSError as e:
        if e.errno not in (22, 38, 95):  # EINVAL, ENOSYS, EOPNOTSUPP
            raise
        return {"op": "signal", "key": key, "ok": False, "error": "unsupported"}
    finally:
        if fd is not None:
            os.close(fd)
    return {"op": "signal", "key": key, "ok": True, "sig": sig}


def main():
    shell_pid = int(os.environ.get("ISLA_PERF_SHELL_PID") or os.getppid())
    try:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        from process_lifetime import die_with_parent
        die_with_parent(os.getppid())
    except Exception:
        pass
    sampler = Sampler(shell_pid)
    try:
        _serve(sampler)
    finally:
        if sampler.gpu_proc is not None:
            sampler.gpu_proc.close()


def _serve(sampler):
    for line in sys.stdin:
        req = {}
        try:
            req = json.loads(line)
            op = req.get("op")
            if op == "sample":
                out = sampler.sample(req)
            elif op == "inspect":
                out = sampler.inspect(req.get("key", ""))
            elif op == "signal":
                out = send_signal(req.get("key", ""), req.get("sig", ""))
            else:
                out = {"op": "error", "error": "unknown op"}
        except Exception as e:  # one bad request must not kill the stream
            out = {"op": "error", "error": f"{type(e).__name__}: {e}"}
        if isinstance(req, dict) and "seq" in req:
            out["seq"] = req["seq"]
        sys.stdout.write(json.dumps(out, separators=(",", ":")) + "\n")
        sys.stdout.flush()


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--gpu-probe":
        from process_lifetime import die_with_parent
        die_with_parent(int(sys.argv[2]))
        os.execvp("nvidia-smi", ["nvidia-smi", "--query-gpu=name,utilization.gpu,memory.used,memory.total,"
                  "temperature.gpu,power.draw,clocks.gr,clocks.max.gr", "--format=csv,noheader,nounits"])
    else:
        main()
