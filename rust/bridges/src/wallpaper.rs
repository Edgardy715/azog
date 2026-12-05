//! Port of bar/scripts/theme-wallpaper.py: catalogue downloads, thumbnails and
//! dominant colours for theme wallpapers. Index files and stdout lines keep the
//! Python script's shape.
use crate::util::{arm_term, capture, fail, print_json, rgb_to_hsv, terminated, Fail, Res};
use nix::fcntl::{Flock, FlockArg};
use nix::sys::signal::{kill, Signal};
use nix::unistd::Pid;
use serde_json::{json, Map, Value};
use std::collections::HashMap;
use std::ffi::OsString;
use std::fs::{self, File, OpenOptions};
use std::io::{BufRead, Read, Write};
use std::os::unix::fs::{MetadataExt, OpenOptionsExt};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, Instant};

const FORMATS: [(&str, &str); 3] = [("JPEG", ".jpg"), ("PNG", ".png"), ("WEBP", ".webp")];
const LIMIT: u64 = 64 * 1024 * 1024;
const NO_CAP: usize = 1 << 28;

fn magick(args: &[&str], tail: &[OsString]) -> Command {
    let mut cmd = Command::new("magick");
    cmd.args(["-limit", "thread", "2", "-limit", "disk", "256MiB"]).args(args).args(tail);
    cmd
}

fn color_value(hue: f64, sat: f64, val: f64) -> Value {
    json!({"hue": hue * 360.0, "sat": sat, "val": val})
}

fn image_info(path: &Path) -> Res<Option<(&'static str, Value)>> {
    let mut signature = Vec::new();
    File::open(path)?.take(12).read_to_end(&mut signature)?;
    let format = if signature.starts_with(b"\xff\xd8\xff") {
        "JPEG"
    } else if signature.starts_with(b"\x89PNG\r\n\x1a\n") {
        "PNG"
    } else if signature.starts_with(b"RIFF") && signature.get(8..12) == Some(b"WEBP") {
        "WEBP"
    } else {
        return Ok(None);
    };
    let mut source = OsString::from(format!("{format}:"));
    source.push(path);
    let cmd = magick(
        &["-regard-warnings"],
        &[source, "-colorspace".into(), "sRGB".into(), "-alpha".into(), "off".into(),
          "-scale".into(), "1x1!".into(), "-depth".into(), "8".into(), "-format".into(),
          "%m %[hex:p{0,0}]\n".into(), "info:".into()],
    );
    let done = capture(cmd, None, Duration::from_secs(30), NO_CAP)?;
    let text = String::from_utf8_lossy(&done.stdout).into_owned();
    let parsed = text.trim_end().split_once(' ').filter(|(name, hex)| {
        !name.is_empty()
            && name.chars().all(|c| c.is_alphanumeric() || c == '_')
            && hex.len() == 6
            && hex.bytes().all(|b| b.is_ascii_hexdigit())
    });
    let Some((name, hex)) = parsed.filter(|_| done.status.success()) else { return Ok(None) };
    let Some((_, suffix)) = FORMATS.iter().find(|(f, _)| *f == name) else { return Ok(None) };
    let rgb: Vec<f64> = (0..3)
        .map(|i| f64::from(u8::from_str_radix(&hex[2 * i..2 * i + 2], 16).unwrap_or(0)) / 255.0)
        .collect();
    let (h, s, v) = rgb_to_hsv(rgb[0], rgb[1], rgb[2]);
    Ok(Some((suffix, color_value(h, s, v))))
}

fn mtime_ns(path: &Path) -> std::io::Result<i64> {
    let m = fs::metadata(path)?;
    Ok(m.mtime() * 1_000_000_000 + m.mtime_nsec())
}

fn thumbnail(root: &Path, path: &Path) -> Option<PathBuf> {
    let folder = root.join(".thumbs");
    fs::create_dir_all(&folder).ok()?;
    let parent = path.parent()?.file_name()?.to_string_lossy().into_owned();
    let stem = path.file_stem()?.to_string_lossy().into_owned();
    let base = format!("{parent}-{stem}");
    let thumb = folder.join(format!("{base}.jpg"));
    if thumb.is_file() && mtime_ns(&thumb).ok()? >= mtime_ns(path).ok()? {
        return Some(thumb);
    }
    let partial = folder.join(format!("{base}.tmp.jpg"));
    let mut source = path.as_os_str().to_owned();
    source.push("[0]");
    let cmd = magick(
        &[],
        &[source, "-colorspace".into(), "sRGB".into(), "-alpha".into(), "off".into(),
          "-thumbnail".into(), "480x270^".into(), "-gravity".into(), "center".into(),
          "-extent".into(), "480x270".into(), "-quality".into(), "82".into(), "-strip".into(),
          partial.clone().into_os_string()],
    );
    let made = capture(cmd, None, Duration::from_secs(60), NO_CAP);
    if !matches!(&made, Ok(m) if m.status.success()) || !partial.is_file() {
        let _ = fs::remove_file(&partial);
        return None;
    }
    fs::rename(&partial, &thumb).ok()?;
    Some(thumb)
}

fn read_index(path: &Path) -> Map<String, Value> {
    match fs::read_to_string(path).ok().and_then(|t| serde_json::from_str(&t).ok()) {
        Some(Value::Object(map)) => map,
        _ => Map::new(),
    }
}

fn write_index(path: &Path, entries: &Map<String, Value>) -> Res<()> {
    let dir = path.parent().unwrap_or(Path::new("."));
    let temporary = dir.join(format!(".{}.{}.tmp", path.file_name().unwrap_or_default().to_string_lossy(), std::process::id()));
    let result = (|| -> std::io::Result<()> {
        let mut file = OpenOptions::new().write(true).create(true).truncate(true).mode(0o600).open(&temporary)?;
        file.write_all(serde_json::to_string_pretty(entries)?.as_bytes())?;
        file.flush()?;
        fs::rename(&temporary, path)
    })();
    if result.is_err() {
        let _ = fs::remove_file(&temporary);
    }
    Ok(result?)
}

fn lock(path: &Path) -> Res<Flock<File>> {
    let file = OpenOptions::new().write(true).create(true).truncate(true).open(path)?;
    Flock::lock(file, FlockArg::LockExclusive).map_err(|(_, e)| Fail::Msg(e.to_string()))
}

fn local_color(path: &Path) -> Res<Option<Value>> {
    let mut source = path.as_os_str().to_owned();
    source.push("[0]");
    let cmd = magick(
        &["-regard-warnings"],
        &[source, "-colorspace".into(), "sRGB".into(), "-alpha".into(), "off".into(),
          "-scale".into(), "48x32!".into(), "+dither".into(), "-colors".into(), "16".into(),
          "-depth".into(), "8".into(), "rgb:-".into()],
    );
    let done = capture(cmd, None, Duration::from_secs(30), NO_CAP)?;
    let pixels = done.stdout;
    if !done.status.success() || pixels.len() != 48 * 32 * 3 {
        return Ok(None);
    }
    let total = pixels.len() / 3;
    let mut order: Vec<[u8; 3]> = Vec::new();
    let mut counts: HashMap<[u8; 3], usize> = HashMap::new();
    let mut sums = [0f64; 3];
    for px in pixels.as_chunks::<3>().0 {
        let key = *px;
        let slot = counts.entry(key).or_insert_with(|| {
            order.push(key);
            0
        });
        *slot += 1;
        for c in 0..3 {
            sums[c] += f64::from(px[c]);
        }
    }
    let (h, s, v) = rgb_to_hsv(sums[0] / (255.0 * total as f64), sums[1] / (255.0 * total as f64), sums[2] / (255.0 * total as f64));
    // Counter.most_common: count descending, ties in first-seen order.
    order.sort_by(|a, b| counts[b].cmp(&counts[a]));
    let round = |x: f64, places: i32| {
        let scale = 10f64.powi(places);
        (x * scale).round() / scale
    };
    let swatches: Vec<Value> = order
        .iter()
        .map(|rgb| {
            let (sh, ss, sv) = rgb_to_hsv(f64::from(rgb[0]) / 255.0, f64::from(rgb[1]) / 255.0, f64::from(rgb[2]) / 255.0);
            json!([round(sh, 4), round(ss, 4), round(sv, 4), round(counts[rgb] as f64 / total as f64, 5)])
        })
        .collect();
    let mut color = color_value(h, s, v);
    color["swatches"] = Value::Array(swatches);
    Ok(Some(color))
}

fn index_local(root: &Path) -> Res<()> {
    let mut line = String::new();
    std::io::stdin().lock().read_line(&mut line)?;
    let paths: Vec<String> = serde_json::from_str(&line).map_err(|e| Fail::Msg(e.to_string()))?;
    fs::create_dir_all(root)?;
    let _guard = lock(&root.join(".colors.lock"))?;
    let index = root.join(".colors-v2.json");
    let previous = read_index(&index);
    let mut entries = Map::new();
    for name in &paths {
        let path = Path::new(name);
        let Ok(meta) = fs::metadata(path) else { continue };
        let stamp = json!([meta.len(), meta.mtime() * 1_000_000_000 + meta.mtime_nsec()]);
        if previous.get(name).and_then(|v| v.get("stamp")) == Some(&stamp) {
            entries.insert(name.clone(), previous[name].clone());
            continue;
        }
        match local_color(path) {
            Ok(color) => {
                entries.insert(name.clone(), json!({"stamp": stamp, "color": color}));
            }
            Err(Fail::Cancelled) => return Err(Fail::Cancelled),
            Err(_) => continue,
        }
    }
    if entries != previous {
        write_index(&index, &entries)?;
    }
    let mut out = Map::new();
    for name in &paths {
        out.insert(name.clone(), entries.get(name).and_then(|e| e.get("color")).cloned().unwrap_or(Value::Null));
    }
    print_json(&Value::Object(out));
    Ok(())
}

fn header_total(headers: &[u8], start: u64) -> u64 {
    let text = String::from_utf8_lossy(headers);
    let last = text.rsplit("HTTP/").next().unwrap_or("");
    let (mut span, mut length) = (None, None);
    for line in last.lines() {
        let lower = line.to_ascii_lowercase();
        if let Some(rest) = lower.strip_prefix("content-range: bytes ") {
            span = rest.split_once('/').and_then(|(range, total)| {
                let (a, b) = range.split_once('-')?;
                let digits = |s: &str| !s.is_empty() && s.bytes().all(|c| c.is_ascii_digit());
                let n: String = total.chars().take_while(char::is_ascii_digit).collect();
                (digits(a) && digits(b) && !n.is_empty()).then(|| n.parse::<u64>().ok()).flatten()
            });
        } else if let Some(rest) = lower.strip_prefix("content-length: ") {
            let n: String = rest.chars().take_while(char::is_ascii_digit).collect();
            length = n.parse::<u64>().ok();
        }
    }
    span.or_else(|| length.map(|l| start + l)).unwrap_or(0)
}

fn transfer(url: &str, partial: &Path, resume: bool) -> Res<i32> {
    let size = |p: &Path| fs::metadata(p).map_or(0, |m| m.len());
    let start = if resume { size(partial) } else { 0 };
    let mut cmd = Command::new("curl");
    cmd.args(["--fail", "--silent", "--show-error", "--location", "--proto", "=https",
              "--proto-redir", "=https", "--connect-timeout", "15", "--max-time", "600",
              "--max-filesize", &LIMIT.to_string(), "--dump-header", "-", "--output"])
        .arg(partial);
    if start > 0 {
        cmd.args(["--continue-at", "-"]);
    }
    cmd.arg("--").arg(url).stdin(Stdio::null()).stdout(Stdio::piped());
    let mut child = cmd.spawn()?;
    let headers = Arc::new(Mutex::new(Vec::new()));
    let mut pipe = child.stdout.take().expect("piped stdout");
    let sink = headers.clone();
    let reader = thread::spawn(move || {
        let mut chunk = [0u8; 4096];
        while let Ok(n) = pipe.read(&mut chunk) {
            if n == 0 {
                break;
            }
            sink.lock().unwrap().extend_from_slice(&chunk[..n]);
        }
    });
    let status = loop {
        if let Some(status) = child.try_wait()? {
            break status;
        }
        if terminated() {
            let _ = kill(Pid::from_raw(child.id() as i32), Signal::SIGTERM);
            let deadline = Instant::now() + Duration::from_secs(5);
            while child.try_wait()?.is_none() {
                if Instant::now() >= deadline {
                    let _ = child.kill();
                    let _ = child.wait();
                    break;
                }
                thread::sleep(Duration::from_millis(10));
            }
            return Err(Fail::Cancelled);
        }
        let total = header_total(&headers.lock().unwrap(), start);
        print_json(&json!({"status": "downloading", "received": size(partial), "total": total}));
        let until = Instant::now() + Duration::from_millis(200);
        while Instant::now() < until && child.try_wait()?.is_none() && !terminated() {
            thread::sleep(Duration::from_millis(10));
        }
    };
    let _ = reader.join();
    Ok(status.code().unwrap_or(-1))
}

fn valid_theme(s: &str) -> bool {
    let b = s.as_bytes();
    (1..=64).contains(&b.len())
        && (b[0].is_ascii_lowercase() || b[0].is_ascii_digit())
        && b.iter().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || *c == b'-')
}

fn valid_item(s: &str) -> bool {
    (1..=64).contains(&s.len()) && s.bytes().all(|c| c.is_ascii_alphanumeric() || c == b'_' || c == b'-')
}

fn valid_url(url: &str) -> bool {
    let Some((scheme, rest)) = url.split_once("://") else { return false };
    if !scheme.eq_ignore_ascii_case("https") {
        return false;
    }
    let authority = &rest[..rest.find(['/', '?', '#']).unwrap_or(rest.len())];
    if authority.contains('@') {
        return false;
    }
    let host = if authority.starts_with('[') {
        authority.find(']').map_or("", |n| &authority[1..n])
    } else {
        authority.split(':').next().unwrap_or("")
    };
    !host.is_empty()
}

fn download(root: &Path, theme: &str, item: &str, url: &str) -> Res<(PathBuf, Value)> {
    if !valid_theme(theme) || !valid_item(item) || !valid_url(url) {
        return fail("Invalid catalog entry");
    }
    let folder = root.join(theme);
    match fs::create_dir(&folder) {
        Err(e) if e.kind() != std::io::ErrorKind::AlreadyExists => return Err(e.into()),
        _ => {}
    }
    let key = format!("wallhaven-{item}");
    let partial = folder.join(format!("{key}.part"));
    for (_, suffix) in FORMATS {
        let existing = folder.join(format!("{key}{suffix}"));
        if existing.is_file() {
            if let Some((_, color)) = image_info(&existing)? {
                return Ok((existing, color));
            }
        }
    }
    let mut code = transfer(url, &partial, true)?;
    if matches!(code, 22 | 33 | 36) && partial.is_file() {
        if let Some((suffix, color)) = image_info(&partial)? {
            let target = folder.join(format!("{key}{suffix}"));
            fs::rename(&partial, &target)?;
            return Ok((target, color));
        }
        if matches!(code, 33 | 36) {
            code = transfer(url, &partial, false)?;
        }
    }
    if code != 0 {
        return fail(format!("curl exited with status {code}"));
    }
    let info = if partial.is_file() { image_info(&partial)? } else { None };
    let Some((suffix, color)) = info else {
        let _ = fs::remove_file(&partial);
        return fail("Downloaded file is not a supported image");
    };
    let target = folder.join(format!("{key}{suffix}"));
    fs::rename(&partial, &target)?;
    Ok((target, color))
}

fn run_catalog(root: &Path, download_args: Option<(String, String, String)>) -> Res<()> {
    if download_args.is_none() && !root.is_dir() {
        return Ok(());
    }
    fs::create_dir_all(root)?;
    let _guard = lock(&root.join(".lock"))?;
    let index = root.join("index.json");
    let original = read_index(&index);
    let mut entries: Map<String, Value> = original
        .iter()
        .filter(|(_, v)| v.get("path").and_then(Value::as_str).is_some_and(|p| Path::new(p).is_file()))
        .map(|(k, v)| (k.clone(), v.clone()))
        .collect();
    let mut fetched = None;
    let mut current = String::new();
    if let Some((theme, item, url)) = &download_args {
        let (path, color) = download(root, theme, item, url)?;
        current = format!("{theme}/{item}");
        entries.insert(
            current.clone(),
            json!({"theme": theme, "id": item, "path": path.to_string_lossy(), "color": color}),
        );
        fetched = Some(path);
    }
    let keys: Vec<String> = entries.keys().cloned().collect();
    for key in keys {
        let value = entries[&key].clone();
        let has_thumb = value.get("thumb").and_then(Value::as_str).is_some_and(|t| Path::new(t).is_file());
        if has_thumb || (fetched.is_some() && key != current) {
            continue;
        }
        let path = value["path"].as_str().unwrap_or_default();
        if let Some(made) = thumbnail(root, Path::new(path)) {
            let mut updated = value;
            updated["thumb"] = json!(made.to_string_lossy());
            entries.insert(key, updated);
        }
    }
    if entries != original {
        write_index(&index, &entries)?;
    }
    if let Some(path) = fetched {
        let size = fs::metadata(&path)?.len();
        print_json(&json!({"status": "ready", "received": size, "total": size}));
    }
    Ok(())
}

pub fn run(args: &[String]) -> i32 {
    let (mut root, mut download_args, mut local) = (None, None, false);
    let mut it = args.iter();
    while let Some(arg) = it.next() {
        match arg.as_str() {
            "--local-index" => local = true,
            "--download" => {
                let rest: Vec<String> = it.by_ref().take(3).cloned().collect();
                if let [a, b, c] = rest.as_slice() {
                    download_args = Some((a.clone(), b.clone(), c.clone()));
                }
            }
            other if root.is_none() && !other.starts_with("--") => root = Some(PathBuf::from(other)),
            _ => {}
        }
    }
    let Some(root) = root.filter(|_| !(local && download_args.is_some())) else {
        eprintln!("usage: theme-wallpaper ROOT [--download THEME ID URL | --local-index]");
        return 2;
    };
    arm_term();
    let outcome = if local { index_local(&root) } else { run_catalog(&root, download_args) };
    match outcome {
        Ok(()) => 0,
        Err(Fail::Cancelled) => {
            print_json(&json!({"status": "cancelled"}));
            2
        }
        Err(Fail::Msg(text)) => {
            eprintln!("{text}");
            1
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn url_and_names_are_validated_like_python() {
        assert!(valid_url("https://w.wallhaven.cc/full/ab/x.jpg"));
        assert!(!valid_url("http://w.wallhaven.cc/x.jpg"));
        assert!(!valid_url("https://user@host/x"));
        assert!(!valid_url("https:///x"));
        assert!(valid_theme("tokyo-night") && !valid_theme("-bad") && !valid_theme("Up"));
        assert!(valid_item("a1_B-2") && !valid_item("a.b") && !valid_item(""));
    }

    #[test]
    fn progress_total_reads_the_last_response() {
        let h = b"HTTP/1.1 301 Moved\r\ncontent-length: 5\r\n\r\nHTTP/2 206\r\nContent-Range: bytes 10-99/100\r\nContent-Length: 90\r\n\r\n";
        assert_eq!(header_total(h, 10), 100);
        assert_eq!(header_total(b"HTTP/2 200\r\ncontent-length: 70\r\n", 5), 75);
        assert_eq!(header_total(b"", 0), 0);
    }
}
