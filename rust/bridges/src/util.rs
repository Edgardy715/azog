//! Shared process, signal and colour helpers for the three bridges.
use std::io::{self, Read, Write};
use std::process::{Command, ExitStatus, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, OnceLock};
use std::thread;
use std::time::{Duration, Instant};

pub enum Fail {
    Cancelled,
    Msg(String),
}
impl From<io::Error> for Fail {
    fn from(e: io::Error) -> Self {
        Fail::Msg(e.to_string())
    }
}
pub type Res<T> = Result<T, Fail>;
pub fn fail<T>(text: impl Into<String>) -> Res<T> {
    Err(Fail::Msg(text.into()))
}

static TERM: OnceLock<Arc<AtomicBool>> = OnceLock::new();
/// Record SIGTERM in a flag; long loops poll `terminated()`.
pub fn arm_term() {
    let flag = TERM.get_or_init(|| Arc::new(AtomicBool::new(false)));
    let _ = signal_hook::flag::register(signal_hook::consts::SIGTERM, flag.clone());
}
pub fn terminated() -> bool {
    TERM.get().is_some_and(|f| f.load(Ordering::Relaxed))
}

pub struct Captured {
    pub status: ExitStatus,
    pub stdout: Vec<u8>,
}

/// Run `cmd`, feed `input`, keep at most `cap` bytes of stdout (one extra byte
/// is kept so callers can tell it overflowed), kill after `limit` or when
/// SIGTERM arrives. Stderr is discarded.
pub fn capture(mut cmd: Command, input: Option<Vec<u8>>, limit: Duration, cap: usize) -> Res<Captured> {
    cmd.stdin(if input.is_some() { Stdio::piped() } else { Stdio::null() })
        .stdout(Stdio::piped())
        .stderr(Stdio::null());
    let mut child = cmd.spawn()?;
    let writer = input.and_then(|data| {
        child.stdin.take().map(|mut stdin| {
            thread::spawn(move || {
                let _ = stdin.write_all(&data);
            })
        })
    });
    let mut stdout = child.stdout.take().expect("piped stdout");
    let reader = thread::spawn(move || {
        let mut kept = Vec::new();
        let mut chunk = [0u8; 16384];
        while let Ok(n) = stdout.read(&mut chunk) {
            if n == 0 {
                break;
            }
            if kept.len() <= cap {
                let room = cap + 1 - kept.len();
                kept.extend_from_slice(&chunk[..n.min(room)]);
            }
        }
        kept
    });
    let started = Instant::now();
    let outcome = loop {
        if let Some(status) = child.try_wait()? {
            break Ok(status);
        }
        if terminated() {
            break Err(Fail::Cancelled);
        }
        if started.elapsed() >= limit {
            break Err(Fail::Msg("timed out".into()));
        }
        thread::sleep(Duration::from_millis(2));
    };
    if outcome.is_err() {
        let _ = child.kill();
        let _ = child.wait();
    }
    if let Some(w) = writer {
        let _ = w.join();
    }
    let stdout = reader.join().unwrap_or_default();
    Ok(Captured { status: outcome?, stdout })
}

/// Python's colorsys.rgb_to_hsv, operation for operation.
pub fn rgb_to_hsv(r: f64, g: f64, b: f64) -> (f64, f64, f64) {
    let maxc = r.max(g).max(b);
    let minc = r.min(g).min(b);
    let v = maxc;
    if minc == maxc {
        return (0.0, 0.0, v);
    }
    let s = (maxc - minc) / maxc;
    let rc = (maxc - r) / (maxc - minc);
    let gc = (maxc - g) / (maxc - minc);
    let bc = (maxc - b) / (maxc - minc);
    let h = if r == maxc {
        bc - gc
    } else if g == maxc {
        2.0 + rc - bc
    } else {
        4.0 + gc - rc
    };
    ((h / 6.0).rem_euclid(1.0), s, v)
}

/// Lightness and saturation of Python's colorsys.rgb_to_hls (hue is unused).
pub fn lightness_saturation(r: f64, g: f64, b: f64) -> (f64, f64) {
    let maxc = r.max(g).max(b);
    let minc = r.min(g).min(b);
    let sumc = maxc + minc;
    let rangec = maxc - minc;
    let l = sumc / 2.0;
    if minc == maxc {
        return (l, 0.0);
    }
    let s = if l <= 0.5 { rangec / sumc } else { rangec / (2.0 - maxc - minc) };
    (l, s)
}

pub fn percent_decode(text: &str) -> String {
    let bytes = text.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            if let Some(v) = text.get(i + 1..i + 3).and_then(|h| u8::from_str_radix(h, 16).ok()) {
                out.push(v);
                i += 3;
                continue;
            }
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

pub fn print_json(value: &serde_json::Value) {
    println!("{value}");
    let _ = io::stdout().flush();
}
