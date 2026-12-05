//! Port of bar/services/artwork_palette.py: one dominant artwork colour, cached.
use crate::util::{capture, fail, lightness_saturation, percent_decode, Fail, Res};
use serde_json::json;
use sha2::{Digest, Sha256};
use std::env;
use std::fs::{self, File};
use std::io::Read;
use std::path::PathBuf;
use std::process::Command;
use std::time::Duration;

const LIMIT: usize = 8 * 1024 * 1024;

fn scheme_of(source: &str) -> &str {
    match source.find(':') {
        Some(n) if n > 0 => {
            let head = &source[..n];
            let mut chars = head.chars();
            let first = chars.next().unwrap_or('0');
            if first.is_ascii_alphabetic()
                && chars.all(|c| c.is_ascii_alphanumeric() || "+-.".contains(c))
            {
                head
            } else {
                ""
            }
        }
        _ => "",
    }
}

fn file_path(source: &str) -> String {
    // urlsplit: "file://host/path?query#frag" -> path
    let rest = &source[source.find(':').map_or(0, |n| n + 1)..];
    let rest = rest.strip_prefix("//").map_or(rest, |r| r.find('/').map_or("", |n| &r[n..]));
    let end = rest.find(['?', '#']).unwrap_or(rest.len());
    percent_decode(&rest[..end])
}

fn cache_dir() -> PathBuf {
    let base = env::var_os("XDG_CACHE_HOME")
        .map(PathBuf::from)
        .or_else(|| env::var_os("HOME").map(|h| PathBuf::from(h).join(".cache")))
        .unwrap_or_else(|| PathBuf::from(".cache"));
    base.join("isla/artwork-palettes")
}

fn valid(color: &str) -> bool {
    color.len() == 7 && color.starts_with('#') && color[1..].chars().all(|c| c.is_ascii_hexdigit())
}

fn fetch(source: &str, scheme: &str) -> Res<Vec<u8>> {
    let data = if scheme == "http" || scheme == "https" {
        let mut curl = Command::new("curl");
        curl.args(["--fail", "--silent", "--location", "--proto", "=http,https", "--proto-redir",
                   "=http,https", "--max-time", "8", "--max-filesize", "8388608",
                   "--user-agent", "Isla/1.0", "--", source]);
        let done = capture(curl, None, Duration::from_secs(9), LIMIT)?;
        if !done.status.success() {
            return fail("Artwork download failed");
        }
        done.stdout
    } else {
        let path = if scheme.is_empty() { source.to_string() } else { file_path(source) };
        let mut data = Vec::new();
        File::open(path)?.take(LIMIT as u64 + 1).read_to_end(&mut data)?;
        data
    };
    if data.len() > LIMIT {
        return fail("Artwork too large");
    }
    Ok(data)
}

/// Pick the colour the Python script picked: max over (score, "#rrggbb").
fn choose(histogram: &str) -> Option<String> {
    let mut best: Option<(f64, String)> = None;
    for line in histogram.lines() {
        let Some((count, color)) = histogram_entry(line) else { continue };
        let rgb: Vec<f64> = (0..3)
            .map(|i| f64::from(u8::from_str_radix(&color[1 + 2 * i..3 + 2 * i], 16).unwrap_or(0)) / 255.0)
            .collect();
        let (light, saturation) = lightness_saturation(rgb[0], rgb[1], rgb[2]);
        let score = (count as f64).sqrt() * (0.15 + saturation) * (1.0 - (light - 0.5).abs());
        let better = match &best {
            None => true,
            Some((s, c)) => score > *s || (score == *s && color > *c),
        };
        if better {
            best = Some((score, color));
        }
    }
    best.map(|(_, color)| color)
}

/// `(\d+):[^\n]*?#([0-9A-Fa-f]{6})\b` on one line.
fn histogram_entry(line: &str) -> Option<(u64, String)> {
    let bytes = line.as_bytes();
    let mut start = 0;
    while start < bytes.len() {
        if !bytes[start].is_ascii_digit() {
            start += 1;
            continue;
        }
        let mut end = start;
        while end < bytes.len() && bytes[end].is_ascii_digit() {
            end += 1;
        }
        if bytes.get(end) == Some(&b':') {
            let mut at = end + 1;
            while let Some(hash) = line[at..].find('#') {
                let from = at + hash + 1;
                let hex = line.get(from..from + 6);
                let word_end = bytes.get(from + 6).is_none_or(|b| !(b.is_ascii_alphanumeric() || *b == b'_'));
                if let Some(hex) = hex.filter(|h| h.bytes().all(|b| b.is_ascii_hexdigit()) && word_end) {
                    return Some((line[start..end].parse().ok()?, format!("#{hex}")));
                }
                at = from;
            }
            return None;
        }
        start = end;
    }
    None
}

fn extract(source: &str) -> Res<String> {
    let scheme = scheme_of(source).to_ascii_lowercase();
    if !["http", "https", "file", ""].contains(&scheme.as_str()) {
        return fail("Unsupported artwork URL");
    }
    let cache = cache_dir();
    fs::create_dir_all(&cache)?;
    let digest = Sha256::digest(source.as_bytes());
    let name: String = digest.iter().map(|b| format!("{b:02x}")).collect();
    let target = cache.join(format!("{name}.json"));
    if let Ok(text) = fs::read_to_string(&target) {
        if let Ok(serde_json::Value::String(color)) = serde_json::from_str(&text) {
            if valid(&color) {
                return Ok(color);
            }
        }
    }
    let data = fetch(source, &scheme)?;
    let mut magick = Command::new("magick");
    magick.args(["-limit", "memory", "64MiB", "-limit", "map", "64MiB", "-", "-thumbnail", "48x48",
                 "-background", "#808080", "-alpha", "remove", "-colors", "8", "-depth", "8",
                 "-format", "%c", "histogram:info:-"]);
    let done = capture(magick, Some(data), Duration::from_secs(6), 1 << 20)?;
    if !done.status.success() {
        return fail("Artwork decode failed");
    }
    let Some(color) = choose(&String::from_utf8_lossy(&done.stdout)) else {
        return fail("No artwork colors");
    };
    let temporary = cache.join(format!("{name}.{}.tmp", std::process::id()));
    let written = fs::write(&temporary, json!(color).to_string()).and_then(|()| fs::rename(&temporary, &target));
    if written.is_err() {
        let _ = fs::remove_file(&temporary);
    }
    prune(&cache);
    Ok(color)
}

fn prune(cache: &PathBuf) {
    let Ok(entries) = fs::read_dir(cache) else { return };
    let mut files: Vec<_> = entries
        .flatten()
        .filter(|e| e.path().extension().is_some_and(|x| x == "json"))
        .filter_map(|e| Some((e.metadata().ok()?.modified().ok()?, e.path())))
        .collect();
    files.sort_by_key(|a| std::cmp::Reverse(a.0));
    for (_, path) in files.into_iter().skip(64) {
        let _ = fs::remove_file(path);
    }
}

pub fn run(args: &[String]) -> i32 {
    crate::util::arm_term();
    let source = args.first().cloned().unwrap_or_default();
    match extract(&source) {
        Err(Fail::Cancelled) => return 143,
        Ok(color) => crate::util::print_json(&json!({"source": source, "color": color})),
        Err(Fail::Msg(_)) => crate::util::print_json(&json!({"source": source, "color": null})),
    }
    0
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn schemes_and_paths_follow_urlsplit() {
        assert_eq!(scheme_of("/tmp/a:b.png"), "");
        assert_eq!(scheme_of("https://x/y"), "https");
        assert_eq!(file_path("file:///tmp/My%20Art.png?x#y"), "/tmp/My Art.png");
        assert_eq!(scheme_of("data:image/png;base64,AA"), "data");
    }

    #[test]
    fn picks_the_saturated_mid_light_colour() {
        let text = "  900: (128,128,128) #808080 srgb(128,128,128)\n   80: (255,  0,  0) #FF0000 red\n";
        assert_eq!(choose(text).as_deref(), Some("#FF0000"));
        assert_eq!(histogram_entry("12: (1,2,3) #0A0b0C srgb"), Some((12, "#0A0b0C".into())));
        assert_eq!(histogram_entry("no data"), None);
    }
}
