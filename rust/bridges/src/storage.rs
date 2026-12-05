//! Port of bar/scripts/isla-device-storage: emit mounted removable USB volumes
//! from `udisksctl monitor` as JSON lines.
use nix::sys::prctl::set_pdeathsig;
use nix::sys::signal::{kill, Signal};
use nix::unistd::{getppid, Pid};
use serde_json::{json, Value};
use std::collections::{HashMap, HashSet};
use std::io::{self, BufRead, BufReader, Write};
use std::os::unix::process::CommandExt;
use std::process::{Command, Stdio};

const PREFIX: &str = "/org/freedesktop/UDisks2/";

/// `\s*([A-Za-z][A-Za-z0-9]*):\s*(.*?)\s*$` applied to each line.
fn fields(output: &str) -> HashMap<String, String> {
    let mut result = HashMap::new();
    for line in output.lines() {
        let line = line.trim_start();
        let end = line.find(|c: char| !c.is_ascii_alphanumeric()).unwrap_or(line.len());
        let (key, rest) = line.split_at(end);
        if key.chars().next().is_some_and(|c| c.is_ascii_alphabetic()) && rest.starts_with(':') {
            result.insert(key.to_string(), rest[1..].trim().to_string());
        }
    }
    result
}

/// Every `'(?:\\.|[^'\\])*'` span, unescaped like ast.literal_eval; spans that
/// Python would reject are skipped.
fn quoted_all(value: &str) -> Vec<String> {
    let chars: Vec<char> = value.chars().collect();
    let mut found = Vec::new();
    let mut i = 0;
    while i < chars.len() {
        if chars[i] != '\'' {
            i += 1;
            continue;
        }
        let mut j = i + 1;
        let mut closed = false;
        while j < chars.len() {
            match chars[j] {
                '\\' if j + 1 < chars.len() => j += 2,
                '\\' => break,
                '\'' => {
                    closed = true;
                    break;
                }
                _ => j += 1,
            }
        }
        if !closed {
            i += 1;
            continue;
        }
        if let Some(text) = unescape(&chars[i + 1..j]) {
            found.push(text);
        }
        i = j + 1;
    }
    found
}

/// Spans Python rejects are dropped by the caller, so the offset bookkeeping
/// above only needs to be right for well-formed input.
fn unescape(body: &[char]) -> Option<String> {
    let mut out = String::new();
    let mut i = 0;
    while i < body.len() {
        let c = body[i];
        i += 1;
        if c != '\\' {
            out.push(c);
            continue;
        }
        let e = *body.get(i)?;
        i += 1;
        match e {
            '\n' => {}
            '\\' | '\'' | '"' => out.push(e),
            'a' => out.push('\x07'),
            'b' => out.push('\x08'),
            'f' => out.push('\x0c'),
            'n' => out.push('\n'),
            'r' => out.push('\r'),
            't' => out.push('\t'),
            'v' => out.push('\x0b'),
            '0'..='7' => {
                let mut value = e.to_digit(8)?;
                for _ in 0..2 {
                    match body.get(i).and_then(|d| d.to_digit(8)) {
                        Some(d) => {
                            value = value * 8 + d;
                            i += 1;
                        }
                        None => break,
                    }
                }
                out.push(char::from_u32(value)?);
            }
            'x' | 'u' | 'U' => {
                let width = match e {
                    'x' => 2,
                    'u' => 4,
                    _ => 8,
                };
                let hex: String = body.get(i..i + width)?.iter().collect();
                if !hex.chars().all(|d| d.is_ascii_hexdigit()) {
                    return None;
                }
                out.push(char::from_u32(u32::from_str_radix(&hex, 16).ok()?)?);
                i += width;
            }
            'N' => return None,
            other => {
                out.push('\\');
                out.push(other);
            }
        }
    }
    Some(out)
}

fn quoted(value: &str) -> String {
    // Python takes the first regex match and, if literal_eval rejects it,
    // returns "" rather than trying the next one.
    let Some(start) = value.find('\'') else { return String::new() };
    let first = quoted_first(&value[start..]);
    first.unwrap_or_default()
}

fn quoted_first(value: &str) -> Option<String> {
    let chars: Vec<char> = value.chars().collect();
    let mut j = 1;
    while j < chars.len() {
        match chars[j] {
            '\\' if j + 1 < chars.len() => j += 2,
            '\\' => return None,
            '\'' => return unescape(&chars[1..j]),
            _ => j += 1,
        }
    }
    None
}

type Runner<'a> = dyn FnMut(&str) -> io::Result<String> + 'a;

fn device_event(object: &str, info: &mut Runner) -> io::Result<Option<Value>> {
    let block = fields(&info(object)?);
    let get = |m: &HashMap<String, String>, k: &str| m.get(k).cloned().unwrap_or_default();
    let device = quoted(&get(&block, "Device"));
    let drive_path = quoted(&get(&block, "Drive"));
    let points = quoted_all(&get(&block, "MountPoints"));
    if !device.starts_with("/dev/") || !drive_path.starts_with(PREFIX) || points.is_empty() {
        return Ok(None);
    }
    let drive = fields(&info(&drive_path[PREFIX.len()..])?);
    if !get(&drive, "Removable").eq_ignore_ascii_case("true")
        || !quoted(&get(&drive, "ConnectionBus")).eq_ignore_ascii_case("usb")
    {
        return Ok(None);
    }
    let size: i64 = get(&block, "Size").parse().unwrap_or(0);
    let name = [quoted(&get(&block, "IdLabel")), quoted(&get(&block, "Name"))]
        .into_iter()
        .find(|n| !n.is_empty())
        .unwrap_or_else(|| device.rsplit('/').next().unwrap_or("").to_string());
    Ok(Some(json!({
        "event": "mounted", "id": format!("{PREFIX}{object}"), "name": name, "size": size,
        "mountPoint": points[0], "device": device, "drive": quoted(&get(&drive, "Device")),
    })))
}

fn object_of(line: &str) -> Option<String> {
    let at = line.find(PREFIX)? + PREFIX.len();
    let tail = &line[at..];
    let end = tail.find(|c: char| !(c.is_ascii_alphanumeric() || c == '_' || c == '/')).unwrap_or(tail.len());
    (end > 0).then(|| tail[..end].trim_end_matches('/').to_string())
}

fn process_lines<I: IntoIterator<Item = String>>(lines: I, info: &mut Runner, emit: &mut dyn FnMut(Value)) {
    let mut active: HashSet<String> = HashSet::new();
    for line in lines {
        if !(line.starts_with("Added ") || line.starts_with("Removed ") || line.contains("PropertiesChanged")) {
            continue;
        }
        let Some(object) = object_of(&line) else { continue };
        let id = format!("{PREFIX}{object}");
        if line.starts_with("Removed ") {
            if active.remove(&id) {
                emit(json!({"event": "removed", "id": id}));
            }
            continue;
        }
        // An object can disappear while its info is being read.
        let Ok(Some(event)) = device_event(&object, info) else { continue };
        if active.insert(id) {
            emit(event);
        }
    }
}

fn udisks_info(object: &str) -> io::Result<String> {
    let out = Command::new("udisksctl").args(["info", "-p", object]).stdin(Stdio::null()).stderr(Stdio::null()).output()?;
    if !out.status.success() {
        return Err(io::Error::other("udisksctl info failed"));
    }
    Ok(String::from_utf8_lossy(&out.stdout).into_owned())
}

fn emit_line(value: Value) {
    let mut out = io::stdout().lock();
    let _ = writeln!(out, "{value}");
    let _ = out.flush();
}

fn on_path(program: &str) -> bool {
    std::env::var_os("PATH").is_some_and(|paths| {
        std::env::split_paths(&paths).any(|dir| {
            use std::os::unix::fs::PermissionsExt;
            std::fs::metadata(dir.join(program)).is_ok_and(|m| m.is_file() && m.permissions().mode() & 0o111 != 0)
        })
    })
}

/// Re-executed as `child-exec PARENT PROGRAM ARGS...`: arm parent-death
/// delivery, then replace this process with the real program (no unsafe code).
pub fn child_exec(args: &[String]) -> i32 {
    let outcome = (|| -> io::Result<()> {
        let parent: i32 = args.first().and_then(|p| p.parse().ok()).ok_or_else(|| io::Error::other("missing parent"))?;
        set_pdeathsig(Signal::SIGTERM).map_err(io::Error::other)?;
        if getppid().as_raw() != parent {
            return Err(io::Error::other("parent exited"));
        }
        let program = args.get(1).ok_or_else(|| io::Error::other("missing program"))?;
        Err(Command::new(program).args(&args[2..]).exec())
    })();
    if let Err(e) = outcome {
        eprintln!("device-storage: child: {e}");
    }
    1
}

pub fn run(_args: &[String]) -> i32 {
    // Ask the kernel to SIGTERM us when the parent (Quickshell) dies.
    let _ = set_pdeathsig(Signal::SIGTERM);
    if getppid().as_raw() == 1 {
        return 0;
    }
    if !on_path("udisksctl") {
        emit_line(json!({"event": "error", "message": "udisksctl no está instalado"}));
        return 1;
    }
    let spawned = std::env::current_exe().and_then(|me| {
        Command::new(me)
            .args(["child-exec", &std::process::id().to_string(), "udisksctl", "monitor"])
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .spawn()
    });
    let mut child = match spawned {
        Ok(child) => child,
        Err(e) => {
            emit_line(json!({"event": "error", "message": e.to_string()}));
            return 1;
        }
    };
    let pid = Pid::from_raw(child.id() as i32);
    if let Ok(mut signals) = signal_hook::iterator::Signals::new([signal_hook::consts::SIGTERM, signal_hook::consts::SIGINT]) {
        std::thread::spawn(move || {
            if signals.forever().next().is_some() {
                let _ = kill(pid, Signal::SIGTERM);
                std::process::exit(0);
            }
        });
    }
    let stdout = child.stdout.take().expect("piped stdout");
    let lines = BufReader::new(stdout).split(b'\n').map_while(Result::ok).map(|b| String::from_utf8_lossy(&b).trim_end_matches('\r').to_string());
    process_lines(lines, &mut udisks_info, &mut emit_line);
    child.wait().ok().and_then(|s| s.code()).unwrap_or(1)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fake(object: &str) -> io::Result<String> {
        Ok(match object {
            "block_devices/sdb1" => "  Device: '/dev/sdb1'\n  Drive: '/org/freedesktop/UDisks2/drives/USB_DISK'\n  IdLabel: 'Travel \\'Disk'\n  Size: 4096\n  MountPoints: ['/run/media/user/Travel\\040Disk']\n",
            "drives/USB_DISK" => "  Device: '/dev/sdb'\n  Removable: true\n  ConnectionBus: 'usb'\n",
            "block_devices/nvme0n1p1" => "  Device: '/dev/nvme0n1p1'\n  Drive: '/org/freedesktop/UDisks2/drives/NVME'\n  Size: 4096\n  MountPoints: ['/home']\n",
            _ => "  Device: '/dev/nvme0n1'\n  Removable: false\n  ConnectionBus: 'pci'\n",
        }
        .to_string())
    }

    #[test]
    fn matches_the_python_self_test() {
        let mut calls = 0;
        let mut info = |o: &str| {
            calls += 1;
            fake(o)
        };
        let mut emitted = Vec::new();
        let lines = [
            "Monitoring the udisks daemon.",
            "Added /org/freedesktop/UDisks2/block_devices/sdb1",
            "/org/freedesktop/UDisks2/block_devices/sdb1: org.freedesktop.DBus.Properties.PropertiesChanged",
            "Added /org/freedesktop/UDisks2/block_devices/nvme0n1p1",
            "Removed /org/freedesktop/UDisks2/block_devices/sdb1",
            "Removed /org/freedesktop/UDisks2/block_devices/sdb1",
        ];
        process_lines(lines.map(String::from), &mut info, &mut |v| emitted.push(v));
        assert_eq!(emitted.len(), 2, "{emitted:?}");
        assert_eq!(
            emitted[0],
            json!({"event": "mounted", "id": "/org/freedesktop/UDisks2/block_devices/sdb1",
                   "name": "Travel 'Disk", "size": 4096,
                   "mountPoint": "/run/media/user/Travel Disk", "device": "/dev/sdb1", "drive": "/dev/sdb"})
        );
        assert_eq!(emitted[1], json!({"event": "removed", "id": emitted[0]["id"]}));
        assert_eq!(calls, 6);
    }

    #[test]
    fn literals_unescape_like_python() {
        assert_eq!(quoted("'a\\x41\\u00e9\\n'"), "aAé\n");
        assert_eq!(quoted("'bad\\xZZ'"), "");
        assert_eq!(quoted("nothing"), "");
        assert_eq!(quoted_all("['/a', '/b\\'c']"), vec!["/a", "/b'c"]);
    }
}
