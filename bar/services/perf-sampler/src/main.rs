//! Azog performance sampler (Rust port of ../perf_sampler.py, same stdin/stdout protocol).
//! One JSON request per line on stdin, one JSON answer per line on stdout; `seq` is echoed.
//! See perf_sampler.py for the semantics (CPU %, process identity "<pid>:<starttime>", etc.).
#![allow(dead_code)]
mod json;
mod sys;

use json::Value;
use std::borrow::Cow;
use std::collections::HashMap;
use std::fmt::Write as _;
use std::fs;
use std::io::{self, BufRead, Read, Write};
use std::os::unix::fs::MetadataExt;
use std::os::unix::process::CommandExt;
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::process::{Command, Stdio};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};
use std::sync::mpsc::{self, Receiver, Sender};
use std::thread::{self, JoinHandle};

const GPU_INTERVAL: Duration = Duration::from_secs(3);
const GPU_TIMEOUT: Duration = Duration::from_secs(2);
const FS_INTERVAL: Duration = Duration::from_secs(10);
const MAX_ROWS: usize = 2000;

type Key = (i64, i64);

// ---- small file helpers -------------------------------------------------------------------

fn text(b: &[u8]) -> Cow<'_, str> {
    String::from_utf8_lossy(b)
}

fn read_string(path: &str) -> io::Result<String> {
    let b = fs::read(path)?;
    Ok(match String::from_utf8(b) {
        Ok(s) => s,
        Err(e) => String::from_utf8_lossy(e.as_bytes()).into_owned(),
    })
}

fn read_int(path: &str) -> Option<i64> {
    read_string(path).ok()?.trim().parse().ok()
}

/// One read(2) into a reused buffer; procfs per-process files come back whole in one call.
fn read_once(path: &str, buf: &mut Vec<u8>) -> Option<usize> {
    let mut f = fs::File::open(path).ok()?;
    if buf.len() < 4096 {
        buf.resize(4096, 0);
    }
    let mut n = loop {
        match f.read(&mut buf[..]) {
            Ok(n) => break n,
            Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
            Err(_) => return None,
        }
    };
    while n == buf.len() {
        let len = buf.len();
        buf.resize(len * 2, 0);
        match f.read(&mut buf[n..]) {
            Ok(0) => break,
            Ok(k) => n += k,
            Err(_) => return None,
        }
    }
    Some(n)
}

fn trunc_chars(s: &str, n: usize) -> &str {
    if s.len() <= n {
        return s;
    }
    match s.char_indices().nth(n) {
        Some((i, _)) => &s[..i],
        None => s,
    }
}

// ---- parsers ------------------------------------------------------------------------------

#[derive(Default)]
struct CpuStat {
    agg: Option<(i64, i64)>,
    cores: Vec<Option<(i64, i64)>>,
    lines: usize, // entries starting with "cpu", aggregate included (len(dict) in the Python)
    procs_running: Option<i64>,
    btime: Option<i64>,
}

fn parse_stat(t: &str) -> Result<CpuStat, String> {
    let mut s = CpuStat::default();
    for line in t.lines() {
        let mut it = line.split_whitespace();
        let first = match it.next() {
            Some(f) => f,
            None => continue,
        };
        if first.starts_with("cpu") {
            let mut v = [0i64; 8];
            for slot in v.iter_mut() {
                match it.next() {
                    Some(x) => *slot = x.parse().map_err(|_| "ValueError: bad /proc/stat".to_string())?,
                    None => break,
                }
            }
            // user nice system idle iowait irq softirq steal; guest is already inside user.
            let val = (v.iter().sum::<i64>(), v[3] + v[4]);
            s.lines += 1;
            if first == "cpu" {
                s.agg = Some(val);
            } else if let Ok(i) = first[3..].parse::<usize>() {
                if i < 4096 {
                    if s.cores.len() <= i {
                        s.cores.resize(i + 1, None);
                    }
                    s.cores[i] = Some(val);
                }
            }
        } else if matches!(first, "procs_running" | "btime") {
            if let Some(n) = it.next().and_then(|x| x.parse::<i64>().ok()) {
                if first == "btime" {
                    s.btime = Some(n);
                } else {
                    s.procs_running = Some(n);
                }
            }
        }
    }
    Ok(s)
}

fn cpu_percent(prev: Option<(i64, i64)>, cur: Option<(i64, i64)>) -> Option<f64> {
    let (p, c) = (prev?, cur?);
    let (dt, di) = (c.0 - p.0, c.1 - p.1);
    if dt <= 0 || di < 0 || di > dt {
        return None;
    }
    Some(100.0 * (dt - di) as f64 / dt as f64)
}

fn rate(prev: Option<i64>, cur: i64, dt: f64) -> Option<f64> {
    let p = prev?;
    if dt <= 0.0 || cur < p {
        return None;
    }
    Some((cur - p) as f64 / dt)
}

#[derive(Default)]
struct MemInfo {
    total: Option<i64>,
    avail: Option<i64>,
    free: i64,
    buffers: i64,
    cached: i64,
    srec: i64,
    shmem: i64,
    swap_total: i64,
    swap_free: i64,
}

fn parse_meminfo(t: &str) -> MemInfo {
    let mut m = MemInfo::default();
    for line in t.lines() {
        let (k, rest) = match line.split_once(':') {
            Some(x) => x,
            None => continue,
        };
        let v = match rest.split_whitespace().next().and_then(|x| x.parse::<i64>().ok()) {
            Some(v) => v * 1024,
            None => continue,
        };
        match k {
            "MemTotal" => m.total = Some(v),
            "MemAvailable" => m.avail = Some(v),
            "MemFree" => m.free = v,
            "Buffers" => m.buffers = v,
            "Cached" => m.cached = v,
            "SReclaimable" => m.srec = v,
            "Shmem" => m.shmem = v,
            "SwapTotal" => m.swap_total = v,
            "SwapFree" => m.swap_free = v,
            _ => {}
        }
    }
    m
}

struct PidStat {
    pid: i64,
    comm: (usize, usize),
    state: u8,
    ppid: i64,
    flags: i64,
    ticks: i64,
    threads: i64,
    start: i64,
    rss_pages: i64,
}

fn parse_pid_stat(b: &[u8]) -> Option<PidStat> {
    let lp = b.iter().position(|&c| c == b'(')?;
    let rp = b.iter().rposition(|&c| c == b')')?;
    if rp < lp {
        return None;
    }
    let pid = std::str::from_utf8(&b[..lp]).ok()?.trim().parse().ok()?;
    let rest = b.get(rp + 2..).unwrap_or(&[]);
    let mut f = [0i64; 22];
    let mut state = 0u8;
    let mut n = 0;
    for tok in rest.split(|c| c.is_ascii_whitespace()).filter(|t| !t.is_empty()) {
        if n == 0 {
            state = tok[0];
        } else if matches!(n, 1 | 6 | 11 | 12 | 17 | 19 | 21) {
            f[n] = std::str::from_utf8(tok).ok()?.parse().ok()?;
        }
        n += 1;
        if n > 21 {
            break;
        }
    }
    if n < 22 {
        return None;
    }
    Some(PidStat {
        pid,
        comm: (lp + 1, rp),
        state,
        ppid: f[1],
        flags: f[6],
        ticks: f[11] + f[12],
        threads: f[17],
        start: f[19],
        rss_pages: f[21],
    })
}

fn parse_key(key: &str) -> Result<(i64, i64), String> {
    let (a, b) = key.split_once(':').unwrap_or((key, ""));
    let num = |s: &str| {
        s.trim()
            .parse::<i64>()
            .map_err(|_| format!("ValueError: invalid literal for int() with base 10: '{s}'"))
    };
    Ok((num(a)?, num(b)?))
}

/// Canonical "<pid>:<start>" check without allocating (Python compares the strings).
fn key_is(sel: &str, pid: i64, start: i64) -> bool {
    let mut buf = String::with_capacity(32);
    let _ = write!(buf, "{pid}:{start}");
    buf == sel
}

fn which(cmd: &str) -> bool {
    use std::os::unix::fs::PermissionsExt;
    let path = std::env::var("PATH").unwrap_or_default();
    path.split(':').filter(|d| !d.is_empty()).any(|d| {
        fs::metadata(format!("{d}/{cmd}")).map(|m| m.is_file() && m.permissions().mode() & 0o111 != 0).unwrap_or(false)
    })
}

fn resolve_user(uid: u32) -> String {
    if let Ok(t) = read_string("/etc/passwd") {
        for line in t.lines() {
            let mut f = line.split(':');
            let (name, _, id) = (f.next(), f.next(), f.next());
            if let (Some(name), Some(id)) = (name, id) {
                if id.parse::<u32>().ok() == Some(uid) {
                    return name.to_string();
                }
            }
        }
    }
    sys::passwd_name(uid).unwrap_or_else(|| uid.to_string())
}

fn build_cmd(raw: &[u8], comm: &str) -> (String, String) {
    let t = text(raw);
    let t = t.trim_end_matches('\0');
    if t.is_empty() {
        return (comm.to_string(), String::new());
    }
    let first = t.split('\0').next().unwrap_or("");
    let prog = first.split(' ').next().unwrap_or("");
    let base = prog.rsplit('/').next().unwrap_or("");
    let name = if base.starts_with(comm) { base.to_string() } else { comm.to_string() };
    let joined: String = t.chars().map(|c| if c == '\0' { ' ' } else { c }).collect();
    (name, trunc_chars(&joined, 400).to_string())
}

// ---- model --------------------------------------------------------------------------------

#[derive(Default)]
struct Row {
    pid: i64,
    ppid: i64,
    start: i64,
    name: String,
    cmd: String,
    user: String,
    mine: bool,
    kthread: bool,
    state: u8,
    cpu: Option<f64>,
    mem: i64,
    threads: i64,
    started: f64,
}

struct Info {
    name: String,
    cmd: String,
    uid: u32,
}

#[derive(Clone, Copy)]
enum Num {
    I(i64),
    F(f64),
}

fn num(out: &mut String, n: Option<Num>) {
    match n {
        Some(Num::I(i)) => json::opt_i(out, Some(i)),
        Some(Num::F(f)) => json::float(out, f),
        None => out.push_str("null"),
    }
}

enum Nv {
    Err,
    Ok { name: String, util: Option<f64>, vram_used: Option<f64>, vram_total: Option<f64>, temp: Option<f64>,
         watts: Option<f64>, freq: Option<f64>, freq_max: Option<f64> },
}

fn parse_nvidia(t: &str) -> Nv {
    let line = t.trim().lines().next().unwrap_or("");
    let f: Vec<&str> = line.split(',').map(|x| x.trim()).collect();
    if f.len() < 8 {
        return Nv::Err;
    }
    let n = |x: &str, scale: f64| x.parse::<f64>().ok().map(|v| v * scale);
    Nv::Ok {
        name: f[0].to_string(),
        util: n(f[1], 1.0),
        vram_used: n(f[2], (1u64 << 20) as f64),
        vram_total: n(f[3], (1u64 << 20) as f64),
        temp: n(f[4], 1.0),
        watts: n(f[5], 1.0),
        freq: n(f[6], 1.0),
        freq_max: n(f[7], 1.0),
    }
}

struct Gpu {
    card: String,
    vendor: String,
    power: String,
    util: Option<Num>,
    vram_used: Option<Num>,
    vram_total: Option<Num>,
    temp: Option<f64>,
    watts: Option<f64>,
    freq: Option<Num>,
    freq_max: Option<Num>,
    name: String,
    note: &'static str,
}

struct Fs {
    mount: String,
    device: String,
    fs: String,
    total: i64,
    used: i64,
    available: i64,
}

#[derive(Default)]
struct Hwmon {
    cpu: Option<String>,
    disk: Option<String>,
}

struct GpuProbe {
    done: Receiver<Nv>,
    stop: Sender<()>,
    worker: Option<JoinHandle<()>>,
}

impl GpuProbe {
    fn spawn() -> io::Result<Self> {
        let expected = std::process::id() as i64;
        let mut command = Command::new("nvidia-smi");
        command.args(["--query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw,clocks.gr,clocks.max.gr",
                      "--format=csv,noheader,nounits"])
            .stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null());
        unsafe { command.pre_exec(move || sys::guard_child(expected)); }
        let mut child = command.spawn()?;
        let (tx, done) = mpsc::channel();
        let (stop, cancel) = mpsc::channel();
        let worker = thread::spawn(move || {
            let deadline = Instant::now() + GPU_TIMEOUT;
            let success = loop {
                match child.try_wait() {
                    Ok(Some(status)) => break status.success(),
                    Err(_) => break false,
                    Ok(None) => {}
                }
                if Instant::now() >= deadline || !matches!(cancel.recv_timeout(Duration::from_millis(20)), Err(mpsc::RecvTimeoutError::Timeout)) {
                    let _ = child.kill();
                    let _ = child.wait();
                    break false;
                }
            };
            let mut output = String::new();
            if success {
                if let Some(mut stdout) = child.stdout.take() {
                    let _ = stdout.read_to_string(&mut output);
                }
            } else {
                let _ = child.kill();
                let _ = child.wait();
            }
            let _ = tx.send(if output.is_empty() { Nv::Err } else { parse_nvidia(&output) });
        });
        Ok(Self { done, stop, worker: Some(worker) })
    }
}

impl Drop for GpuProbe {
    fn drop(&mut self) {
        let _ = self.stop.send(());
        if let Some(worker) = self.worker.take() {
            let _ = worker.join();
        }
    }
}

struct Sampler {
    proc_root: String,
    sys_root: String,
    hz: f64,
    page: i64,
    shell_pid: i64,
    uid: u32,
    cpu_count: usize,
    prev_cpu: Option<CpuStat>,
    prev_t: Option<Instant>,
    prev_net: HashMap<String, (i64, i64)>,
    prev_disk: HashMap<String, (i64, i64, i64)>,
    prev_ticks: HashMap<Key, i64>,
    prev_census_total: Option<i64>,
    prev_shell_ticks: Option<(Key, i64)>,
    cur_ticks: HashMap<Key, i64>,
    info: HashMap<Key, Info>,
    users: HashMap<u32, String>,
    self_times: Option<(f64, Instant)>,
    fs_cache: Vec<Fs>,
    fs_at: Option<Instant>,
    gpu_cache: Option<Nv>,
    gpu_at: Option<Instant>,
    gpu_proc: Option<GpuProbe>,
    hwmon: Hwmon,
    cpu_limits: (Option<f64>, Option<f64>),
    cpu_model: String,
    kernel: String,
    btime: i64,
    rows: Vec<Row>,
    nrows: usize,
    buf: Vec<u8>,
    buf2: Vec<u8>,
    path: String,
    order: Vec<usize>,
}

fn env_or(name: &str, default: &str) -> String {
    std::env::var(name).unwrap_or_else(|_| default.to_string())
}

fn hwmon_limits(input: Option<&str>) -> (Option<f64>, Option<f64>) {
    let base = input.and_then(|p| p.strip_suffix("_input"));
    let get = |suffix: &str| base.and_then(|b| read_int(&format!("{b}{suffix}"))).filter(|v| *v != 0).map(|v| v as f64 / 1000.0);
    (get("_max"), get("_crit"))
}

impl Sampler {
    fn new() -> Self {
        let proc_root = env_or("ISLA_PERF_PROC", "/proc");
        let sys_root = env_or("ISLA_PERF_SYS", "/sys");
        let shell_pid = std::env::var("ISLA_PERF_SHELL_PID")
            .ok()
            .and_then(|s| s.trim().parse::<i64>().ok())
            .filter(|p| *p != 0)
            .unwrap_or_else(sys::parent_pid);
        let hwmon = scan_hwmon(&sys_root);
        let cpu_limits = hwmon_limits(hwmon.cpu.as_deref());
        let cpu_model = read_string(&format!("{proc_root}/cpuinfo")).map(|t| cpu_model(&t)).unwrap_or_default();
        let btime = read_string(&format!("{proc_root}/stat")).ok().and_then(|t| parse_stat(&t).ok()).and_then(|s| s.btime).unwrap_or(0);
        Sampler {
            proc_root,
            sys_root,
            hz: sys::clk_tck() as f64,
            page: sys::page_size(),
            shell_pid,
            uid: sys::get_uid(),
            cpu_count: sys::online_cpus(),
            prev_cpu: None,
            prev_t: None,
            prev_net: HashMap::new(),
            prev_disk: HashMap::new(),
            prev_ticks: HashMap::new(),
            prev_census_total: None,
            prev_shell_ticks: None,
            cur_ticks: HashMap::new(),
            info: HashMap::new(),
            users: HashMap::new(),
            self_times: None,
            fs_cache: Vec::new(),
            fs_at: None,
            gpu_cache: None,
            gpu_at: None,
            gpu_proc: None,
            hwmon,
            cpu_limits,
            cpu_model,
            kernel: sys::kernel_release(),
            btime,
            rows: Vec::new(),
            nrows: 0,
            buf: vec![0; 4096],
            buf2: Vec::new(),
            path: String::new(),
            order: Vec::new(),
        }
    }

    fn temp(&self, path: &Option<String>) -> Option<f64> {
        read_int(path.as_deref()?).map(|v| v as f64 / 1000.0)
    }

    fn cpu_freq(&self) -> (Option<f64>, Option<f64>) {
        let mut sum = 0i64;
        let mut max = 0i64;
        let mut n = 0usize;
        for i in 0..self.cpu_count {
            if let Some(v) = read_int(&format!("{}/devices/system/cpu/cpu{i}/cpufreq/scaling_cur_freq", self.sys_root)) {
                if v != 0 {
                    sum += v;
                    max = max.max(v);
                    n += 1;
                }
            }
        }
        if n == 0 {
            (None, None)
        } else {
            (Some(sum as f64 / n as f64 / 1000.0), Some(max as f64 / 1000.0))
        }
    }

    // GPU: never wakes a runtime-suspended device; NVIDIA is queried asynchronously.
    fn gpus(&mut self, want: bool) -> Vec<Gpu> {
        let now = Instant::now();
        if let Some(probe) = self.gpu_proc.as_ref() {
            if let Ok(result) = probe.done.try_recv() {
                self.gpu_cache = Some(result);
                self.gpu_proc = None;
            }
        }
        let mut result = Vec::new();
        let base = format!("{}/class/drm", self.sys_root);
        let mut cards: Vec<String> = match fs::read_dir(&base) {
            Ok(rd) => rd
                .filter_map(|e| e.ok())
                .map(|e| e.file_name().to_string_lossy().into_owned())
                .filter(|c| c.starts_with("card") && !c.contains('-'))
                .collect(),
            Err(_) => return result,
        };
        cards.sort();
        for card in cards {
            let dev = format!("{base}/{card}/device");
            let vendor = read_string(&format!("{dev}/vendor")).map(|s| s.trim().to_string()).unwrap_or_default();
            let power = read_string(&format!("{dev}/power/runtime_status")).map(|s| s.trim().to_string()).unwrap_or_else(|_| "active".into());
            let mut g = Gpu {
                card: card.clone(),
                vendor: match vendor.as_str() {
                    "0x10de" => "NVIDIA".into(),
                    "0x1002" => "AMD".into(),
                    "0x8086" => "Intel".into(),
                    v => v.to_string(),
                },
                power: power.clone(),
                util: None, vram_used: None, vram_total: None, temp: None, watts: None, freq: None, freq_max: None,
                name: String::new(),
                note: "",
            };
            if power != "active" {
                g.note = "asleep";
            } else if vendor == "0x10de" {
                if !which("nvidia-smi") {
                    g.note = "unsupported";
                } else {
                    let due = self.gpu_at.map_or(true, |t| now.duration_since(t) >= GPU_INTERVAL);
                    if want && self.gpu_proc.is_none() && due {
                        self.gpu_at = Some(now);
                        match GpuProbe::spawn()
                        {
                            Ok(c) => self.gpu_proc = Some(c),
                            Err(_) => self.gpu_cache = Some(Nv::Err),
                        }
                    }
                    match &self.gpu_cache {
                        None => g.note = "pending",
                        Some(Nv::Err) => g.note = "error",
                        Some(Nv::Ok { name, util, vram_used, vram_total, temp, watts, freq, freq_max }) => {
                            g.name = name.clone();
                            g.util = util.map(Num::F);
                            g.vram_used = vram_used.map(Num::F);
                            g.vram_total = vram_total.map(Num::F);
                            g.temp = *temp;
                            g.watts = *watts;
                            g.freq = freq.map(Num::F);
                            g.freq_max = freq_max.map(Num::F);
                        }
                    }
                }
            } else if vendor == "0x1002" {
                g.util = read_int(&format!("{dev}/gpu_busy_percent")).map(Num::I);
                g.vram_used = read_int(&format!("{dev}/mem_info_vram_used")).map(Num::I);
                g.vram_total = read_int(&format!("{dev}/mem_info_vram_total")).map(Num::I);
                if let Ok(rd) = fs::read_dir(format!("{dev}/hwmon")) {
                    for h in rd.filter_map(|e| e.ok()) {
                        let h = h.file_name().to_string_lossy().into_owned();
                        g.temp = read_int(&format!("{dev}/hwmon/{h}/temp1_input")).map(|t| t as f64 / 1000.0);
                        g.watts = read_int(&format!("{dev}/hwmon/{h}/power1_average")).map(|p| p as f64 / 1e6);
                    }
                }
            } else if vendor == "0x8086" {
                g.freq = read_int(&format!("{base}/{card}/gt_act_freq_mhz")).map(Num::I);
                g.freq_max = read_int(&format!("{base}/{card}/gt_max_freq_mhz")).map(Num::I);
                g.note = "busy-unsupported"; // engine busy needs perf counters (root or CAP_PERFMON)
            }
            result.push(g);
        }
        result
    }

    fn filesystems(&mut self) -> &Vec<Fs> {
        let now = Instant::now();
        if !self.fs_cache.is_empty() && self.fs_at.map_or(false, |t| now.duration_since(t) < FS_INTERVAL) {
            return &self.fs_cache;
        }
        let mut seen: Vec<String> = Vec::new();
        let mut out = Vec::new();
        let mounts = read_string(&format!("{}/self/mounts", self.proc_root)).unwrap_or_default();
        for line in mounts.lines() {
            let f: Vec<&str> = line.split_whitespace().collect();
            if f.len() < 3 || !f[0].starts_with("/dev/") || f[2] == "squashfs" || f[2] == "iso9660" {
                continue;
            }
            // One row per block device: btrfs subvolumes of one disk would otherwise repeat it.
            if seen.iter().any(|s| s == f[0]) {
                continue;
            }
            let mnt = f[1].replace("\\040", " ");
            let (total, used, avail) = match sys::fs_usage(&mnt) {
                Some(v) => v,
                None => continue,
            };
            seen.push(f[0].to_string());
            if total <= 0 {
                continue;
            }
            out.push(Fs { mount: mnt, device: f[0].to_string(), fs: f[2].to_string(), total, used, available: avail });
        }
        self.fs_cache = out;
        self.fs_at = Some(now);
        &self.fs_cache
    }

    fn user_name(&mut self, uid: u32) -> &str {
        self.users.entry(uid).or_insert_with(|| resolve_user(uid))
    }

    // Fill self.rows[..self.nrows] from either the shell PID or a complete census.
    fn scan_processes(&mut self, total: i64, d_total: Option<i64>, summary_only: bool) -> i64 {
        // Other PIDs use the interval since the previous complete census.
        let census_delta = self.prev_census_total.map(|p| total - p);
        let shell_name = self.shell_pid.to_string();
        let mut shell_ticks = None;
        let mut n_threads = 0i64;
        let mut count = 0usize;
        self.cur_ticks.clear();
        let (hz, page, btime, my_uid) = (self.hz, self.page, self.btime, self.uid);
        let mut dirlist = |name: &[u8]| {
            if name.is_empty() || !name.iter().all(u8::is_ascii_digit) {
                return;
            }
            let pidname = match std::str::from_utf8(name) {
                Ok(s) => s,
                Err(_) => return,
            };
            self.path.clear();
            self.path.push_str(&self.proc_root);
            self.path.push('/');
            self.path.push_str(pidname);
            let dirlen = self.path.len();
            self.path.push_str("/stat");
            let n = match read_once(&self.path, &mut self.buf) {
                Some(n) => n,
                None => return,
            };
            let st = match parse_pid_stat(&self.buf[..n]) {
                Some(s) => s,
                None => return,
            };
            let key = (st.pid, st.start);
            let comm = text(&self.buf[st.comm.0..st.comm.1]);
            let kthread = st.flags & 0x0020_0000 != 0 || st.pid == 2 || st.ppid == 2;
            if !self.info.contains_key(&key) {
                self.path.truncate(dirlen);
                let uid = match fs::metadata(&self.path) {
                    Ok(m) => m.uid(),
                    Err(_) => return, // vanished
                };
                let (iname, icmd) = if kthread {
                    (String::new(), String::new())
                } else {
                    self.path.push_str("/cmdline");
                    self.buf2.clear();
                    match fs::File::open(&self.path).and_then(|mut f| f.read_to_end(&mut self.buf2)) {
                        Ok(_) => build_cmd(&self.buf2, &comm),
                        Err(_) => (comm.to_string(), String::new()),
                    }
                };
                self.info.insert(key, Info { name: iname, cmd: icmd, uid });
            }
            let info = &self.info[&key];
            if !self.users.contains_key(&info.uid) {
                self.users.insert(info.uid, resolve_user(info.uid));
            }
            if !summary_only {
                self.cur_ticks.insert(key, st.ticks);
            }
            let (previous, period) = if st.pid == self.shell_pid {
                shell_ticks = Some((key, st.ticks));
                (self.prev_shell_ticks.filter(|(k, _)| *k == key).map(|(_, ticks)| ticks), d_total)
            } else {
                (self.prev_ticks.get(&key).copied(), census_delta)
            };
            if count == self.rows.len() {
                self.rows.push(Row::default());
            }
            let r = &mut self.rows[count];
            count += 1;
            r.pid = st.pid;
            r.ppid = st.ppid;
            r.start = st.start;
            r.name.clear();
            r.cmd.clear();
            if kthread {
                r.name.push_str(&comm);
            } else {
                r.name.push_str(&info.name);
                r.cmd.push_str(&info.cmd);
            }
            r.user.clear();
            r.user.push_str(&self.users[&info.uid]);
            r.mine = info.uid == my_uid;
            r.kthread = kthread;
            r.state = st.state;
            r.cpu = match (previous, period) {
                (Some(p), Some(d)) if d > 0 && st.ticks >= p => Some(f64::min(100.0, 100.0 * (st.ticks - p) as f64 / d as f64)),
                _ => None,
            };
            r.mem = st.rss_pages * page;
            r.threads = st.threads;
            r.started = btime as f64 + st.start as f64 / hz;
            n_threads += st.threads;
        };
        if summary_only {
            dirlist(shell_name.as_bytes());
        } else {
            sys::for_each_entry(&self.proc_root.clone(), &mut dirlist);
        }
        self.nrows = count;
        self.prev_shell_ticks = shell_ticks;
        if summary_only {
            return n_threads;
        }
        self.prev_census_total = Some(total);
        std::mem::swap(&mut self.prev_ticks, &mut self.cur_ticks);
        // PID-reuse safe caches: drop entries of processes that are gone.
        if self.info.len() > self.prev_ticks.len() * 2 + 64 {
            let live = &self.prev_ticks;
            self.info.retain(|k, _| live.contains_key(k));
        }
        n_threads
    }

    fn sample(&mut self, req: &Value, out: &mut String) -> Result<(), String> {
        let t0 = Instant::now();
        let now = t0;
        let dt = self.prev_t.map(|p| now.duration_since(p).as_secs_f64());
        let stat_text = read_string(&format!("{}/stat", self.proc_root)).map_err(|e| format!("OSError: {e}"))?;
        let cpus = parse_stat(&stat_text)?;
        let agg = cpus.agg.ok_or("KeyError: 'cpu'")?;
        let prev = self.prev_cpu.take().unwrap_or_default();
        let d_total = prev.agg.map(|p| agg.0 - p.0);
        let ncores = cpus.lines.saturating_sub(1);
        let core_pct: Vec<Option<f64>> = (0..ncores)
            .map(|i| cpu_percent(prev.cores.get(i).copied().flatten(), cpus.cores.get(i).copied().flatten()))
            .collect();
        let (freq, freq_max) = self.cpu_freq();
        let load: Option<Vec<f64>> = read_string(&format!("{}/loadavg", self.proc_root)).ok().and_then(|t| {
            let v: Vec<f64> = t.split_whitespace().take(3).filter_map(|x| x.parse().ok()).collect();
            if v.len() == 3 { Some(v) } else { None }
        });

        write!(out, "{{\"op\":\"sample\",\"t\":").ok();
        json::float(out, SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs_f64()).unwrap_or(0.0));
        out.push_str(",\"dt\":");
        match dt {
            Some(d) => json::float(out, d),
            None => out.push('0'),
        }
        out.push_str(",\"cpu\":{\"total\":");
        json::opt_f(out, cpu_percent(prev.agg, cpus.agg));
        out.push_str(",\"cores\":[");
        for (i, c) in core_pct.iter().enumerate() {
            if i > 0 {
                out.push(',');
            }
            json::opt_f(out, *c);
        }
        out.push_str("],\"freq\":");
        json::opt_f(out, freq);
        out.push_str(",\"freqMax\":");
        json::opt_f(out, freq_max);
        out.push_str(",\"temp\":");
        json::opt_f(out, self.temp(&self.hwmon.cpu));
        out.push_str(",\"tempHigh\":");
        json::opt_f(out, self.cpu_limits.0);
        out.push_str(",\"tempCrit\":");
        json::opt_f(out, self.cpu_limits.1);
        out.push_str(",\"load\":");
        match &load {
            Some(v) => {
                out.push('[');
                for (i, x) in v.iter().enumerate() {
                    if i > 0 {
                        out.push(',');
                    }
                    json::float(out, *x);
                }
                out.push(']');
            }
            None => out.push_str("null"),
        }
        write!(out, ",\"threads\":{ncores},\"running\":").ok();
        json::opt_i(out, cpus.procs_running);
        out.push('}');

        // memory
        let mi = read_string(&format!("{}/meminfo", self.proc_root)).map(|t| parse_meminfo(&t)).map_err(|e| format!("OSError: {e}"))?;
        out.push_str(",\"mem\":");
        match (mi.total, mi.avail) {
            (Some(total), Some(avail)) if total != 0 => {
                let cache = mi.buffers + mi.cached + mi.srec - mi.shmem;
                write!(out, "{{\"total\":{total},\"available\":{avail},\"used\":{},\"cache\":{},\"free\":{},\"swapTotal\":{},\"swapUsed\":{}}}",
                       (total - avail).max(0), cache.max(0), mi.free, mi.swap_total, (mi.swap_total - mi.swap_free).max(0)).ok();
            }
            _ => out.push_str("null"),
        }

        // network: only interfaces backed by a device
        let mut net_raw: Vec<(String, (i64, i64))> = Vec::new();
        if let Ok(t) = read_string(&format!("{}/net/dev", self.proc_root)) {
            for line in t.lines().skip(2) {
                let (name, rest) = line.split_once(':').unwrap_or((line, ""));
                let f: Vec<&str> = rest.split_whitespace().collect();
                if f.len() >= 9 {
                    if let (Ok(rx), Ok(tx)) = (f[0].parse(), f[8].parse()) {
                        net_raw.push((name.trim().to_string(), (rx, tx)));
                    }
                }
            }
        }
        net_raw.sort_by(|a, b| a.0.cmp(&b.0));
        let dtv = dt.unwrap_or(0.0);
        let mut ifaces = String::new();
        let (mut rx_sum, mut tx_sum) = (0.0f64, 0.0f64);
        let (mut rx_ok, mut tx_ok) = (false, false);
        let (mut rx_tot, mut tx_tot, mut n_if) = (0i64, 0i64, 0usize);
        for (name, (rx, tx)) in &net_raw {
            if fs::metadata(format!("{}/class/net/{name}/device", self.sys_root)).is_err() {
                continue;
            }
            let p = self.prev_net.get(name);
            let r = rate(p.map(|x| x.0), *rx, dtv);
            let w = rate(p.map(|x| x.1), *tx, dtv);
            let oper = read_string(&format!("{}/class/net/{name}/operstate", self.sys_root)).map(|s| s.trim().to_string()).unwrap_or_else(|_| "unknown".into());
            if n_if > 0 {
                ifaces.push(',');
            }
            ifaces.push_str("{\"name\":");
            json::string(&mut ifaces, name);
            ifaces.push_str(",\"rx\":");
            json::opt_f(&mut ifaces, r);
            ifaces.push_str(",\"tx\":");
            json::opt_f(&mut ifaces, w);
            write!(ifaces, ",\"up\":{},\"rxTotal\":{rx},\"txTotal\":{tx}}}", oper == "up").ok();
            n_if += 1;
            rx_tot += rx;
            tx_tot += tx;
            if let Some(r) = r { rx_sum += r; rx_ok = true; }
            if let Some(w) = w { tx_sum += w; tx_ok = true; }
        }
        self.prev_net = net_raw.into_iter().collect();
        out.push_str(",\"net\":{\"rx\":");
        json::opt_f(out, if rx_ok { Some(rx_sum) } else { None });
        out.push_str(",\"tx\":");
        json::opt_f(out, if tx_ok { Some(tx_sum) } else { None });
        out.push_str(",\"interfaces\":[");
        out.push_str(&ifaces);
        out.push_str("],\"rxTotal\":");
        json::opt_i(out, if n_if > 0 { Some(rx_tot) } else { None });
        out.push_str(",\"txTotal\":");
        json::opt_i(out, if n_if > 0 { Some(tx_tot) } else { None });
        out.push('}');

        // disks: whole physical disks only
        let mut disk_raw: Vec<(String, (i64, i64, i64))> = Vec::new();
        if let Ok(t) = read_string(&format!("{}/diskstats", self.proc_root)) {
            for line in t.lines() {
                let f: Vec<&str> = line.split_whitespace().collect();
                if f.len() >= 14 {
                    if let (Ok(a), Ok(b), Ok(c)) = (f[5].parse::<i64>(), f[9].parse::<i64>(), f[12].parse::<i64>()) {
                        disk_raw.push((f[2].to_string(), (a * 512, b * 512, c)));
                    }
                }
            }
        }
        disk_raw.sort_by(|a, b| a.0.cmp(&b.0));
        let mut devs = String::new();
        let (mut read_total, mut write_total): (Option<i64>, Option<i64>) = (None, None);
        let (mut rsum, mut wsum) = (0.0f64, 0.0f64);
        let (mut r_ok, mut w_ok) = (false, false);
        let mut n_dev = 0usize;
        for (name, (rd, wr, busy_ms)) in &disk_raw {
            if fs::metadata(format!("{}/block/{name}/device", self.sys_root)).is_err() {
                continue;
            }
            read_total = Some(read_total.unwrap_or(0) + rd);
            write_total = Some(write_total.unwrap_or(0) + wr);
            let p = self.prev_disk.get(name);
            let busy = rate(p.map(|x| x.2), *busy_ms, dtv);
            let model = read_string(&format!("{}/block/{name}/device/model", self.sys_root)).map(|s| s.trim().to_string()).unwrap_or_default();
            let (r, w) = (rate(p.map(|x| x.0), *rd, dtv), rate(p.map(|x| x.1), *wr, dtv));
            if n_dev > 0 {
                devs.push(',');
            }
            devs.push_str("{\"name\":");
            json::string(&mut devs, name);
            devs.push_str(",\"model\":");
            json::string(&mut devs, &model);
            devs.push_str(",\"read\":");
            json::opt_f(&mut devs, r);
            devs.push_str(",\"write\":");
            json::opt_f(&mut devs, w);
            devs.push_str(",\"busy\":");
            json::opt_f(&mut devs, busy.map(|b| f64::min(100.0, b / 10.0)));
            devs.push('}');
            n_dev += 1;
            if let Some(r) = r { rsum += r; r_ok = true; }
            if let Some(w) = w { wsum += w; w_ok = true; }
        }
        self.prev_disk = disk_raw.into_iter().collect();
        out.push_str(",\"disk\":{\"read\":");
        json::opt_f(out, if r_ok { Some(rsum) } else { None });
        out.push_str(",\"write\":");
        json::opt_f(out, if w_ok { Some(wsum) } else { None });
        out.push_str(",\"devices\":[");
        out.push_str(&devs);
        out.push_str("],\"readTotal\":");
        json::opt_i(out, read_total);
        out.push_str(",\"writeTotal\":");
        json::opt_i(out, write_total);
        out.push_str(",\"filesystems\":[");
        for (i, f) in self.filesystems().iter().enumerate() {
            if i > 0 {
                out.push(',');
            }
            out.push_str("{\"mount\":");
            json::string(out, &f.mount);
            out.push_str(",\"device\":");
            json::string(out, &f.device);
            out.push_str(",\"fs\":");
            json::string(out, &f.fs);
            write!(out, ",\"total\":{},\"used\":{},\"available\":{}}}", f.total, f.used, f.available).ok();
        }
        out.push_str("],\"temp\":");
        json::opt_f(out, self.temp(&self.hwmon.disk));
        out.push('}');

        let want_procs = req.get("procs").map_or(true, Value::truthy);
        let summary_only = !want_procs && req.get("summaryOnly").is_some_and(Value::truthy);
        let n_threads = self.scan_processes(agg.0, d_total, summary_only);
        self.prev_cpu = Some(cpus);
        self.prev_t = Some(now);

        let gpus = self.gpus(req.get("gpu").map_or(true, Value::truthy));
        out.push_str(",\"gpus\":[");
        for (i, g) in gpus.iter().enumerate() {
            if i > 0 {
                out.push(',');
            }
            out.push_str("{\"card\":");
            json::string(out, &g.card);
            out.push_str(",\"vendor\":");
            json::string(out, &g.vendor);
            out.push_str(",\"power\":");
            json::string(out, &g.power);
            out.push_str(",\"util\":");
            num(out, g.util);
            out.push_str(",\"vramUsed\":");
            num(out, g.vram_used);
            out.push_str(",\"vramTotal\":");
            num(out, g.vram_total);
            out.push_str(",\"temp\":");
            json::opt_f(out, g.temp);
            out.push_str(",\"watts\":");
            json::opt_f(out, g.watts);
            out.push_str(",\"freq\":");
            num(out, g.freq);
            out.push_str(",\"freqMax\":");
            num(out, g.freq_max);
            out.push_str(",\"name\":");
            json::string(out, &g.name);
            out.push_str(",\"note\":");
            json::string(out, g.note);
            out.push('}');
        }
        out.push_str("],\"system\":{\"cpuModel\":");
        json::string(out, &self.cpu_model);
        out.push_str(",\"kernel\":");
        json::string(out, &self.kernel);
        out.push_str(",\"uptime\":");
        let uptime = read_string(&format!("{}/uptime", self.proc_root)).ok().and_then(|t| t.split_whitespace().next().and_then(|x| x.parse::<f64>().ok()));
        json::opt_f(out, uptime);
        if summary_only {
            out.push_str("},\"counts\":null");
        } else {
            write!(out, "}},\"counts\":{{\"processes\":{},\"threads\":{n_threads}}}", self.nrows).ok();
        }

        let rows = std::mem::take(&mut self.rows);
        let n = self.nrows;
        if want_procs {
            let scope = req.get("scope").map_or("all".to_string(), Value::py_str);
            let q_full = req.get("query").map_or(String::new(), Value::py_str);
            let q = trunc_chars(&q_full, 120).to_lowercase();
            let mut order = std::mem::take(&mut self.order);
            order.clear();
            for (i, r) in rows[..n].iter().enumerate() {
                if (scope != "mine" || r.mine) && (scope == "kernel" || !r.kthread) && matches(r, &q) {
                    order.push(i);
                }
            }
            let sort = req.get("sort").map_or("cpu".to_string(), Value::py_str);
            sort_rows(&rows, &mut order, &sort, req.get("desc").map_or(true, Value::truthy));
            order.truncate(MAX_ROWS);
            out.push_str(",\"procs\":[");
            for (i, &ix) in order.iter().enumerate() {
                if i > 0 {
                    out.push(',');
                }
                write_row(out, &rows[ix]);
            }
            out.push(']');
            self.order = order;
            // The selection may be hidden by the filter or the row cap; report it on its own.
            let sel = req.get("selected").map_or(String::new(), Value::py_str);
            if !sel.is_empty() {
                out.push_str(",\"selectedKey\":");
                json::string(out, &sel);
                out.push_str(",\"selected\":");
                match rows[..n].iter().find(|r| key_is(&sel, r.pid, r.start)) {
                    Some(r) => write_row(out, r),
                    None => out.push_str("null"),
                }
            }
        }
        out.push_str(",\"shell\":");
        self.shell(&rows[..n], summary_only, out);
        self.rows = rows;

        let mine = sys::process_cpu_seconds();
        out.push_str(",\"sampler\":{\"cpu\":");
        let cpu = self.self_times.map(|(m0, t0)| 100.0 * (mine - m0) / f64::max(1e-6, now.duration_since(t0).as_secs_f64()) / self.cpu_count as f64);
        json::opt_f(out, cpu);
        out.push_str(",\"ms\":");
        json::float(out, t0.elapsed().as_secs_f64() * 1000.0);
        out.push_str(",\"rss\":");
        let rss = fs::read(format!("{}/self/stat", self.proc_root)).ok().and_then(|b| parse_pid_stat(&b)).map(|s| s.rss_pages * self.page);
        json::opt_i(out, rss);
        out.push('}');
        self.self_times = Some((mine, now));
        Ok(())
    }

    fn shell(&self, rows: &[Row], summary_only: bool, out: &mut String) {
        let find = |pid: i64| rows.iter().rposition(|r| r.pid == pid);
        let main = match find(self.shell_pid) {
            Some(m) => m,
            None => {
                write!(out, "{{\"pid\":{},\"alive\":false}}", self.shell_pid).ok();
                return;
            }
        };
        let mut ancestors: Vec<usize> = Vec::new();
        let mut cur = Some(main);
        let mut guard = 0;
        while let Some(c) = cur {
            if rows[c].ppid <= 0 || guard > 4096 {
                break;
            }
            guard += 1;
            cur = find(rows[c].ppid);
            if let Some(a) = cur {
                ancestors.push(a);
            }
        }
        let mut tree: Vec<usize> = Vec::new();
        let mut stack = vec![main];
        let mut seen = vec![false; rows.len()];
        while let Some(i) = stack.pop() {
            if std::mem::replace(&mut seen[i], true) {
                continue;
            }
            tree.push(i);
            stack.extend(rows.iter().enumerate().filter(|(_, r)| r.ppid == rows[i].pid).map(|(j, _)| j));
        }
        let m = &rows[main];
        let root = &self.proc_root;
        let mut pss = None;
        if let Ok(t) = read_string(&format!("{root}/{}/smaps_rollup", self.shell_pid)) {
            for line in t.lines() {
                if let Some(v) = line.strip_prefix("Pss:") {
                    pss = v.split_whitespace().next().and_then(|x| x.parse::<i64>().ok()).map(|v| v * 1024);
                }
            }
        }
        let fds = if summary_only { None } else {
            fs::read_dir(format!("{root}/{}/fd", self.shell_pid)).ok().map(|d| d.count() as i64)
        };
        let io = if summary_only { None } else {
            read_io(&format!("{root}/{}/io", self.shell_pid)).ok().filter(|v| !v.is_empty())
        };
        write!(out, "{{\"pid\":{},\"alive\":true,\"key\":\"{}:{}\",\"name\":", self.shell_pid, m.pid, m.start).ok();
        json::string(out, &m.name);
        out.push_str(",\"cmd\":");
        json::string(out, &m.cmd);
        out.push_str(",\"cpu\":");
        json::opt_f(out, m.cpu);
        write!(out, ",\"mem\":{},\"pss\":", m.mem).ok();
        json::opt_i(out, pss);
        write!(out, ",\"threads\":{},\"fds\":", m.threads).ok();
        json::opt_i(out, fds);
        out.push_str(",\"started\":");
        json::float(out, m.started);
        out.push_str(",\"io\":");
        write_io(out, io.as_deref());
        out.push_str(",\"helpers\":[");
        for (i, &ix) in tree.iter().skip(1).enumerate() {
            if i > 0 {
                out.push(',');
            }
            write_row(out, &rows[ix]);
        }
        out.push_str("],\"treeCpu\":");
        let cpus: Vec<f64> = tree.iter().filter_map(|&i| rows[i].cpu).collect();
        json::opt_f(out, if cpus.is_empty() { None } else { Some(cpus.iter().sum()) });
        write!(out, ",\"treeMem\":{},\"ancestors\":[", tree.iter().map(|&i| rows[i].mem).sum::<i64>()).ok();
        for (i, &a) in ancestors.iter().enumerate() {
            if i > 0 {
                out.push(',');
            }
            write!(out, "\"{}:{}\"", rows[a].pid, rows[a].start).ok();
        }
        out.push_str("]}");
    }

    fn inspect(&self, key: &str, out: &mut String) -> Result<(), String> {
        let (pid, start) = parse_key(key)?;
        let gone = |out: &mut String| {
            out.push_str("{\"op\":\"inspect\",\"key\":");
            json::string(out, key);
            out.push_str(",\"error\":\"gone\"");
        };
        let base = format!("{}/{pid}", self.proc_root);
        let st = fs::read(format!("{base}/stat")).ok().and_then(|b| parse_pid_stat(&b));
        let st = match st {
            Some(s) if s.start == start => s,
            _ => {
                gone(out);
                return Ok(());
            }
        };
        let link = |n: &str| fs::read_link(format!("{base}/{n}")).ok().map(|p| p.to_string_lossy().into_owned());
        let (mut swap, mut peak, mut cv, mut ci) = (None, None, None, None);
        if let Ok(t) = read_string(&format!("{base}/status")) {
            for line in t.lines() {
                let (k, v) = line.split_once(':').unwrap_or((line, ""));
                let val = || v.split_whitespace().next().and_then(|x| x.parse::<i64>().ok());
                match k {
                    "VmSwap" => swap = val().map(|x| x * 1024),
                    "VmHWM" => peak = val().map(|x| x * 1024),
                    "voluntary_ctxt_switches" => cv = val(),
                    "nonvoluntary_ctxt_switches" => ci = val(),
                    _ => {}
                }
            }
        }
        let io = read_io(&format!("{base}/io")).ok();
        let cmd = read_string(&format!("{base}/cmdline")).map(|s| s.replace('\0', " ")).unwrap_or_default();
        let cmd = cmd.trim();
        let fds = fs::read_dir(format!("{base}/fd")).ok().map(|d| d.count() as i64);
        let cgroup = read_string(&format!("{base}/cgroup")).map(|s| s.trim().rsplit(':').next().unwrap_or("").to_string()).unwrap_or_default();
        let parent = fs::read(format!("{}/{}/stat", self.proc_root, st.ppid))
            .ok()
            .and_then(|b| parse_pid_stat(&b).map(|s| text(&b[s.comm.0..s.comm.1]).into_owned()))
            .unwrap_or_default();
        out.push_str("{\"op\":\"inspect\",\"key\":");
        json::string(out, key);
        out.push_str(",\"cmd\":");
        json::string(out, trunc_chars(cmd, 4000));
        out.push_str(",\"exe\":");
        json::opt_s(out, link("exe").as_deref());
        out.push_str(",\"cwd\":");
        json::opt_s(out, link("cwd").as_deref());
        out.push_str(",\"swap\":");
        json::opt_i(out, swap);
        out.push_str(",\"peak\":");
        json::opt_i(out, peak);
        out.push_str(",\"ctxVoluntary\":");
        json::opt_i(out, cv);
        out.push_str(",\"ctxInvoluntary\":");
        json::opt_i(out, ci);
        out.push_str(",\"io\":");
        write_io(out, io.as_deref());
        out.push_str(",\"fds\":");
        json::opt_i(out, fds);
        out.push_str(",\"cgroup\":");
        json::string(out, &cgroup);
        out.push_str(",\"parent\":");
        json::string(out, &parent);
        write!(out, ",\"ppid\":{}", st.ppid).ok();
        Ok(())
    }

    /// Signal a process only if <pid>:<starttime> still names it (no PID-reuse kills).
    fn signal(&self, key: &str, sig: Option<&str>, out: &mut String) -> Result<(), String> {
        out.push_str("{\"op\":\"signal\",\"key\":");
        json::string(out, key);
        let fail = |out: &mut String, e: &str| {
            let _ = write!(out, ",\"ok\":false,\"error\":\"{e}\"");
        };
        let (pid, start) = match parse_key(key) {
            Ok(v) => v,
            Err(_) => {
                fail(out, "invalid");
                return Ok(());
            }
        };
        let signum = match sig {
            Some("TERM") => 15,
            Some("KILL") => 9,
            _ => 0,
        };
        if pid <= 1 || pid > i32::MAX as i64 || signum == 0 {
            fail(out, "invalid");
            return Ok(());
        }
        let fd = match sys::open_pidfd(pid) {
            Ok(fd) => fd,
            Err(e) => {
                match e {
                    3 => fail(out, "gone"),
                    1 | 13 => fail(out, "permission"),
                    22 | 38 | 95 => fail(out, "unsupported"),
                    _ => return Err(format!("OSError: [Errno {e}] {}", io::Error::from_raw_os_error(e))),
                }
                return Ok(());
            }
        };
        let cur = fs::read(format!("{}/{pid}/stat", self.proc_root)).ok().and_then(|b| parse_pid_stat(&b)).map(|s| s.start);
        if cur != Some(start) {
            fail(out, "gone");
            return Ok(());
        }
        match sys::signal_pidfd(&fd, signum) {
            Ok(()) => {
                out.push_str(",\"ok\":true,\"sig\":");
                json::string(out, sig.unwrap_or(""));
            }
            Err(3) => fail(out, "gone"),      // ESRCH
            Err(1) => fail(out, "permission"), // EPERM
            Err(22 | 38 | 95) => fail(out, "unsupported"),
            Err(e) => return Err(format!("OSError: [Errno {e}] {}", io::Error::from_raw_os_error(e))),
        }
        Ok(())
    }
}

fn read_io(path: &str) -> io::Result<Vec<(&'static str, i64)>> {
    let t = read_string(path)?;
    let mut v = Vec::new();
    for line in t.lines() {
        let (k, val) = line.split_once(':').unwrap_or((line, ""));
        let k = match k {
            "read_bytes" => "read_bytes",
            "write_bytes" => "write_bytes",
            _ => continue,
        };
        if let Ok(n) = val.trim().parse() {
            v.push((k, n));
        }
    }
    Ok(v)
}

fn write_io(out: &mut String, io: Option<&[(&'static str, i64)]>) {
    match io {
        None => out.push_str("null"),
        Some(v) => {
            out.push('{');
            for (i, (k, n)) in v.iter().enumerate() {
                if i > 0 {
                    out.push(',');
                }
                let _ = write!(out, "\"{k}\":{n}");
            }
            out.push('}');
        }
    }
}

fn write_row(out: &mut String, r: &Row) {
    let _ = write!(out, "{{\"key\":\"{}:{}\",\"pid\":{},\"ppid\":{},\"name\":", r.pid, r.start, r.pid, r.ppid);
    json::string(out, &r.name);
    out.push_str(",\"cmd\":");
    json::string(out, &r.cmd);
    out.push_str(",\"user\":");
    json::string(out, &r.user);
    let _ = write!(out, ",\"mine\":{},\"kthread\":{},\"state\":", r.mine, r.kthread);
    json::string(out, std::str::from_utf8(&[r.state]).unwrap_or("?"));
    out.push_str(",\"cpu\":");
    json::opt_f(out, r.cpu);
    let _ = write!(out, ",\"mem\":{},\"threads\":{},\"started\":", r.mem, r.threads);
    json::float(out, r.started);
    out.push('}');
}

fn contains_ci(hay: &str, q: &str) -> bool {
    if q.is_ascii() {
        let (h, n) = (hay.as_bytes(), q.as_bytes());
        n.is_empty() || (h.len() >= n.len() && h.windows(n.len()).any(|w| w.eq_ignore_ascii_case(n)))
    } else {
        hay.to_lowercase().contains(q)
    }
}

/// `q` is already lowercased.
fn matches(r: &Row, q: &str) -> bool {
    if q.is_empty() {
        return true;
    }
    contains_ci(&r.name, q) || contains_ci(&r.cmd, q) || contains_ci(&r.user, q) || r.pid.to_string() == q
}

fn sort_rows(rows: &[Row], order: &mut Vec<usize>, key: &str, desc: bool) {
    // Coarse buckets keep rows from swapping on noise; pid breaks ties deterministically.
    let dir = |o: std::cmp::Ordering| if desc { o.reverse() } else { o };
    match key {
        "cpu" => {
            let k = |r: &Row| (((r.cpu.unwrap_or(0.0) * 2.0).round_ties_even()) as i64, if desc { -r.pid } else { r.pid });
            order.sort_by(|&a, &b| dir(k(&rows[a]).cmp(&k(&rows[b]))));
        }
        "mem" => {
            let k = |r: &Row| (r.mem >> 20, if desc { -r.pid } else { r.pid });
            order.sort_by(|&a, &b| dir(k(&rows[a]).cmp(&k(&rows[b]))));
        }
        "name" | "user" => {
            let mut keyed: Vec<(String, i64, usize)> = order
                .iter()
                .map(|&i| (if key == "name" { rows[i].name.to_lowercase() } else { rows[i].user.to_lowercase() }, rows[i].pid, i))
                .collect();
            keyed.sort_by(|a, b| dir((&a.0, a.1).cmp(&(&b.0, b.1))));
            *order = keyed.into_iter().map(|k| k.2).collect();
        }
        _ => order.sort_by(|&a, &b| dir(rows[a].pid.cmp(&rows[b].pid))),
    }
}

fn cpu_model(t: &str) -> String {
    for line in t.lines() {
        if let Some((k, v)) = line.split_once(':') {
            if matches!(k.trim(), "model name" | "Hardware" | "cpu model") {
                return v.split_whitespace().collect::<Vec<_>>().join(" ");
            }
        }
    }
    String::new()
}

fn scan_hwmon(sys_root: &str) -> Hwmon {
    let base = format!("{sys_root}/class/hwmon");
    let mut names: Vec<String> = match fs::read_dir(&base) {
        Ok(rd) => rd.filter_map(|e| e.ok()).map(|e| e.file_name().to_string_lossy().into_owned()).collect(),
        Err(_) => return Hwmon::default(),
    };
    names.sort();
    let mut found = Hwmon::default();
    for h in names {
        let path = format!("{base}/{h}");
        let name = match read_string(&format!("{path}/name")) {
            Ok(n) => n.trim().to_string(),
            Err(_) => continue,
        };
        let mut labels: Vec<(String, String)> = Vec::new();
        if let Ok(rd) = fs::read_dir(&path) {
            for e in rd.filter_map(|e| e.ok()) {
                let fname = e.file_name().to_string_lossy().into_owned();
                if fname.starts_with("temp") && fname.ends_with("_input") && fname.len() >= 10 {
                    let idx = &fname[4..fname.len() - 6];
                    let label = read_string(&format!("{path}/temp{idx}_label")).map(|s| s.trim().to_string()).unwrap_or_else(|_| format!("temp{idx}"));
                    let file = format!("{path}/{fname}");
                    match labels.iter_mut().find(|(l, _)| *l == label) {
                        Some(slot) => slot.1 = file,
                        None => labels.push((label, file)),
                    }
                }
            }
        }
        let get = |l: &str| labels.iter().find(|(k, _)| k == l).map(|(_, v)| v.clone());
        let first = || labels.first().map(|(_, v)| v.clone());
        if name == "coretemp" {
            found.cpu = get("Package id 0").or_else(first);
        } else if (name == "k10temp" || name == "zenpower") && found.cpu.is_none() {
            found.cpu = get("Tctl").or_else(|| get("Tdie")).or_else(first);
        } else if name == "nvme" && found.disk.is_none() {
            found.disk = get("Composite").or_else(first);
        }
    }
    found
}

fn err(out: &mut String, msg: &str) {
    out.push_str("{\"op\":\"error\",\"error\":");
    json::string(out, msg);
}

fn handle(s: &mut Sampler, parsed: &Result<Value, String>, out: &mut String) {
    let req = match parsed {
        Err(e) => return err(out, &format!("JSONDecodeError: {e}")),
        Ok(v @ Value::Obj(_)) => v,
        Ok(v) => return err(out, &format!("AttributeError: '{}' object has no attribute 'get'", v.type_name())),
    };
    let key = || req.get("key").map_or(String::new(), Value::py_str);
    let result = match req.get("op").and_then(Value::as_str) {
        Some("sample") => s.sample(req, out),
        Some("inspect") => s.inspect(&key(), out),
        Some("signal") => s.signal(&key(), req.get("sig").and_then(Value::as_str), out),
        _ => return err(out, "unknown op"),
    };
    if let Err(m) = result {
        out.clear();
        err(out, &m);
    }
}

fn main() {
    sys::die_with_parent();
    std::panic::set_hook(Box::new(|_| {}));
    let mut sampler = Sampler::new();
    let stdin = io::stdin();
    let mut input = stdin.lock();
    let stdout = io::stdout();
    let mut output = stdout.lock();
    let mut line: Vec<u8> = Vec::new();
    let mut out = String::with_capacity(1 << 16);
    loop {
        line.clear();
        match input.read_until(b'\n', &mut line) {
            Ok(0) | Err(_) => break,
            Ok(_) => {}
        }
        out.clear();
        let parsed = json::parse(&text(&line));
        let caught = catch_unwind(AssertUnwindSafe(|| handle(&mut sampler, &parsed, &mut out)));
        if let Err(p) = caught {
            out.clear();
            let msg = p.downcast_ref::<&str>().map(|s| s.to_string()).or_else(|| p.downcast_ref::<String>().cloned()).unwrap_or_default();
            err(&mut out, &format!("RuntimeError: {msg}"));
        }
        if let Ok(req @ Value::Obj(_)) = &parsed {
            if let Some(seq) = req.get("seq") {
                out.push_str(",\"seq\":");
                json::value(&mut out, seq);
            }
        }
        out.push_str("}\n");
        if output.write_all(out.as_bytes()).and_then(|_| output.flush()).is_err() {
            break;
        }
    }
}
