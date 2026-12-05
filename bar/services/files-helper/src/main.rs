//! azog-files-helper: Rust port of services/files_helper.py with the same NDJSON protocol.
//!
//! CLI: azog-files-helper <op>; reads one JSON request line from stdin and writes NDJSON events:
//!   {"event":"progress","done":n,"total":n,"current":s}
//!   {"event":"item_error","path":s,"error":s}
//!   {"event":"done","ok":b,"cancelled":b,"undo":{...}|null,"result":...}
//! Ops: conflicts, copy, move, moveback, trash, restore, rename, mkdir, thumb. The Python file is the
//! specification: nothing here deletes user data definitively (trash renames, a cross-device move
//! deletes only what it copied without error).
#[allow(dead_code)]
#[path = "../../perf-sampler/src/json.rs"]
mod json;
mod md5;
mod sys;

use json::Value;
use std::ffi::{OsStr, OsString};
use std::fs::{self, File, OpenOptions};
use std::io::{self, BufRead, Read, Write};
use std::os::fd::AsRawFd;
use std::os::unix::ffi::{OsStrExt, OsStringExt};
use std::os::unix::fs::{DirBuilderExt, MetadataExt, OpenOptionsExt, PermissionsExt};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::Ordering;
use std::time::{Duration, Instant};

const CHUNK: usize = 1024 * 1024;
const PROGRESS_INTERVAL: Duration = Duration::from_millis(50); // max 20 progress events per second
const EXDEV: i32 = 18;
const ENOENT: i32 = 2;
const EEXIST: i32 = 17;

// --------------------------------------------------------------------------
// errors, Python-style messages

/// An OSError: `errno` is 0 for the ones raised without one.
struct Oe {
    errno: i32,
    msg: String,
}

struct Cancelled;
enum Fail {
    Cancelled,
    Os(Oe),
}
impl From<Oe> for Fail {
    fn from(e: Oe) -> Fail {
        Fail::Os(e)
    }
}
impl From<Cancelled> for Fail {
    fn from(_: Cancelled) -> Fail {
        Fail::Cancelled
    }
}

/// Unexpected failure: reported like the Python "last resort" and exits 1.
struct Fatal(String);

fn py_repr(s: &OsStr) -> String {
    let text = String::from_utf8_lossy(s.as_bytes());
    let quote = if text.contains('\'') && !text.contains('"') { '"' } else { '\'' };
    let mut out = String::new();
    out.push(quote);
    for c in text.chars() {
        match c {
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if c == quote => {
                out.push('\\');
                out.push(c);
            }
            c if (c as u32) < 0x20 || c as u32 == 0x7f => out.push_str(&format!("\\x{:02x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push(quote);
    out
}

fn oe_build(e: &io::Error, f1: Option<&Path>, f2: Option<&Path>) -> Oe {
    let errno = e.raw_os_error().unwrap_or(0);
    let mut msg = match e.raw_os_error() {
        Some(n) => format!("[Errno {n}] {}", sys::strerror(n)),
        None => e.to_string(),
    };
    if let Some(a) = f1 {
        msg.push_str(": ");
        msg.push_str(&py_repr(a.as_os_str()));
        if let Some(b) = f2 {
            msg.push_str(" -> ");
            msg.push_str(&py_repr(b.as_os_str()));
        }
    }
    Oe { errno, msg }
}
fn oe(e: io::Error, a: &Path) -> Oe {
    oe_build(&e, Some(a), None)
}
fn oe2(e: io::Error, a: &Path, b: &Path) -> Oe {
    oe_build(&e, Some(a), Some(b))
}
fn oe0(e: io::Error) -> Oe {
    oe_build(&e, None, None)
}
fn oe_errno(n: i32, a: &Path) -> Oe {
    oe(io::Error::from_raw_os_error(n), a)
}
fn oe_text(n: i32, text: &str) -> Oe {
    Oe { errno: n, msg: format!("[Errno {n}] {text}") }
}
fn oe_plain(text: &str) -> Oe {
    Oe { errno: 0, msg: text.to_string() }
}
fn exc_name(errno: i32) -> &'static str {
    match errno {
        ENOENT => "FileNotFoundError",
        EEXIST => "FileExistsError",
        1 | 13 => "PermissionError",
        21 => "IsADirectoryError",
        20 => "NotADirectoryError",
        _ => "OSError",
    }
}

// --------------------------------------------------------------------------
// path helpers (os.path semantics on bytes)

fn lossy(p: &Path) -> String {
    p.to_string_lossy().into_owned()
}
fn basename(p: &Path) -> OsString {
    let b = p.as_os_str().as_bytes();
    let i = b.iter().rposition(|&c| c == b'/').map(|i| i + 1).unwrap_or(0);
    OsString::from_vec(b[i..].to_vec())
}
fn dirname(p: &Path) -> PathBuf {
    let b = p.as_os_str().as_bytes();
    let i = b.iter().rposition(|&c| c == b'/').map(|i| i + 1).unwrap_or(0);
    let mut head = &b[..i];
    if head.iter().any(|&c| c != b'/') {
        while head.last() == Some(&b'/') {
            head = &head[..head.len() - 1];
        }
    }
    PathBuf::from(OsString::from_vec(head.to_vec()))
}
fn lexists(p: &Path) -> bool {
    fs::symlink_metadata(p).is_ok()
}
fn is_dir(p: &Path) -> bool {
    fs::metadata(p).map(|m| m.is_dir()).unwrap_or(false)
}
/// isdir and not islink
fn is_real_dir(p: &Path) -> bool {
    fs::symlink_metadata(p).map(|m| m.is_dir()).unwrap_or(false)
}
/// pathlib-style normalisation of a base directory (no "//", no "." parts, no trailing "/").
fn pathlib_norm(p: PathBuf) -> PathBuf {
    let b = p.as_os_str().as_bytes();
    let mut out: Vec<u8> = Vec::new();
    if b.first() == Some(&b'/') {
        out.push(b'/');
    }
    let mut first = true;
    for part in b.split(|&c| c == b'/').filter(|s| !s.is_empty() && *s != b".") {
        if !first {
            out.push(b'/');
        }
        out.extend_from_slice(part);
        first = false;
    }
    if out.is_empty() {
        out.push(b'.');
    }
    PathBuf::from(OsString::from_vec(out))
}

/// os.path.realpath (non-strict): symlinks resolved as far as they exist.
fn realpath(p: &Path) -> PathBuf {
    let mut pending: Vec<Vec<u8>> = p.as_os_str().as_bytes().split(|&c| c == b'/').rev().map(|s| s.to_vec()).collect();
    let mut result = PathBuf::from("/");
    let mut links = 0;
    while let Some(part) = pending.pop() {
        if part.is_empty() || part == b"." {
            continue;
        }
        if part == b".." {
            result.pop();
            continue;
        }
        let next = result.join(OsStr::from_bytes(&part));
        match fs::read_link(&next) {
            Ok(target) if links < 255 => {
                links += 1;
                if target.is_absolute() {
                    result = PathBuf::from("/");
                }
                for s in target.as_os_str().as_bytes().split(|&c| c == b'/').rev() {
                    pending.push(s.to_vec());
                }
            }
            _ => result = next,
        }
    }
    result
}

fn inside(child: &Path, parent: &Path) -> bool {
    let child = realpath(child);
    let parent = realpath(parent);
    if child == parent {
        return true;
    }
    let pb = parent.as_os_str().as_bytes();
    let mut prefix = pb.to_vec();
    while prefix.last() == Some(&b'/') {
        prefix.pop();
    }
    prefix.push(b'/');
    child.as_os_str().as_bytes().starts_with(&prefix)
}

fn same_device(path: &Path, other: &Path) -> Result<bool, Oe> {
    let a = fs::symlink_metadata(path).map_err(|e| oe(e, path))?;
    let b = fs::metadata(other).map_err(|e| oe(e, other))?;
    Ok(a.dev() == b.dev())
}

// --------------------------------------------------------------------------
// validation and naming

fn require_abs(v: Option<&Value>, what: &str) -> Result<PathBuf, String> {
    let bad = || format!("{what} must be an absolute path");
    let s = v.and_then(Value::as_str).ok_or_else(bad)?;
    if s.is_empty() || s.contains('\0') || !s.starts_with('/') {
        return Err(bad());
    }
    let mut path = s;
    if s.len() > 1 {
        path = s.trim_end_matches('/');
        if path.is_empty() {
            path = "/";
        }
    }
    let base = path.rsplit('/').next().unwrap_or("");
    if base == "." || base == ".." {
        return Err(format!("{what} may not end in '.' or '..'"));
    }
    Ok(PathBuf::from(path))
}

fn require_name(v: Option<&Value>) -> Result<OsString, String> {
    match v.and_then(Value::as_str) {
        Some(s) if !s.is_empty() && s != "." && s != ".." && !s.contains('/') && !s.contains('\0') => Ok(OsString::from(s)),
        _ => Err("invalid name".to_string()),
    }
}

/// os.path.splitext
fn splitext(name: &[u8]) -> (&[u8], &[u8]) {
    let sep = name.iter().rposition(|&c| c == b'/').map(|i| i as isize).unwrap_or(-1);
    let dot = name.iter().rposition(|&c| c == b'.').map(|i| i as isize).unwrap_or(-1);
    if dot > sep {
        let mut fi = sep + 1;
        while fi < dot {
            if name[fi as usize] != b'.' {
                return (&name[..dot as usize], &name[dot as usize..]);
            }
            fi += 1;
        }
    }
    (name, &name[name.len()..])
}

fn split_name(name: &[u8]) -> (&[u8], &[u8]) {
    let (stem, ext) = splitext(name);
    if stem.is_empty() {
        return (name, &name[name.len()..]);
    }
    (stem, ext)
}

/// name, "stem (2).ext", "stem (3).ext", ...
fn candidate_name(name: &OsStr, n: u64) -> OsString {
    if n <= 1 {
        return name.to_os_string();
    }
    let (stem, ext) = split_name(name.as_bytes());
    let mut out = stem.to_vec();
    out.extend_from_slice(format!(" ({n})").as_bytes());
    out.extend_from_slice(ext);
    OsString::from_vec(out)
}

fn unique_name(dest_dir: &Path, name: &OsStr) -> OsString {
    let mut n = 1;
    loop {
        let c = candidate_name(name, n);
        if !lexists(&dest_dir.join(&c)) {
            return c;
        }
        n += 1;
    }
}

fn plan_conflicts(sources: &[Value], dest: &Path) -> Result<Vec<String>, String> {
    let mut out: Vec<String> = Vec::new();
    for s in sources {
        let source = require_abs(Some(s), "path")?;
        if realpath(&dirname(&source)) == realpath(dest) {
            continue; // pasting into the source folder: the helper keeps both
        }
        let name = basename(&source);
        if !name.is_empty() && lexists(&dest.join(&name)) {
            let n = name.to_string_lossy().into_owned();
            if !out.contains(&n) {
                out.push(n);
            }
        }
    }
    Ok(out)
}

// --------------------------------------------------------------------------
// events

fn emit_line(line: &mut String) {
    line.push('\n');
    let mut o = io::stdout().lock();
    if o.write_all(line.as_bytes()).and_then(|_| o.flush()).is_err() {
        std::process::exit(1); // BrokenPipeError in the Python
    }
}

fn emit_error(path: &str, error: &str) {
    let mut s = String::from("{\"event\":\"item_error\",\"path\":");
    json::string(&mut s, path);
    s.push_str(",\"error\":");
    json::string(&mut s, error);
    s.push('}');
    emit_line(&mut s);
}

enum Res {
    Null,
    Str(String),
    List(Vec<String>),
}

struct Done {
    ok: bool,
    cancelled: bool,
    undo: Option<String>, // serialised JSON
    result: Res,
}

fn emit_done(d: &Done) {
    let mut s = String::from("{\"event\":\"done\",\"ok\":");
    json::boolean(&mut s, d.ok);
    s.push_str(",\"cancelled\":");
    json::boolean(&mut s, d.cancelled);
    s.push_str(",\"undo\":");
    match &d.undo {
        Some(u) => s.push_str(u),
        None => s.push_str("null"),
    }
    s.push_str(",\"result\":");
    match &d.result {
        Res::Null => s.push_str("null"),
        Res::Str(v) => json::string(&mut s, v),
        Res::List(items) => {
            s.push('[');
            for (i, v) in items.iter().enumerate() {
                if i > 0 {
                    s.push(',');
                }
                json::string(&mut s, v);
            }
            s.push(']');
        }
    }
    s.push('}');
    emit_line(&mut s);
}

/// Emits the item_error now and returns the failed done event (emitted by main).
fn rejected(message: &str, path: &str) -> Done {
    emit_error(path, message);
    Done { ok: false, cancelled: false, undo: None, result: Res::Null }
}

// --------------------------------------------------------------------------
// progress / context

struct Ctx {
    total: u64,
    done: u64,
    errors: u32,
    last: Option<Instant>,
    current: String,
}

impl Ctx {
    fn new(total: u64) -> Ctx {
        Ctx { total, done: 0, errors: 0, last: None, current: String::new() }
    }
    fn check(&self) -> Result<(), Cancelled> {
        if sys::CANCEL.load(Ordering::Relaxed) {
            Err(Cancelled)
        } else {
            Ok(())
        }
    }
    fn error(&mut self, path: &Path, message: &str) {
        self.errors += 1;
        emit_error(&lossy(path), message);
    }
    fn progress(&mut self, force: bool) {
        let now = Instant::now();
        if !force {
            if let Some(l) = self.last {
                if now.duration_since(l) < PROGRESS_INTERVAL {
                    return;
                }
            }
        }
        self.last = Some(now);
        let mut s = format!("{{\"event\":\"progress\",\"done\":{},\"total\":{},\"current\":", self.done.min(self.total), self.total);
        json::string(&mut s, &self.current);
        s.push('}');
        emit_line(&mut s);
    }
    fn advance(&mut self, amount: u64) {
        self.done += amount;
        self.progress(false);
    }
    fn settle(&mut self, value: u64, current: Option<&Path>) {
        if let Some(c) = current {
            self.current = lossy(c);
        }
        self.done = self.done.max(value);
        self.progress(false);
    }
    fn finish(&self, cancelled: bool, undo: Option<String>, result: Res) -> Done {
        Done { ok: !cancelled && self.errors == 0, cancelled, undo, result }
    }
}

/// Progress cost of a tree: bytes of regular files, 1 for every other node.
fn cost_of(path: &Path) -> u64 {
    let st = match fs::symlink_metadata(path) {
        Ok(s) => s,
        Err(_) => return 1,
    };
    if st.is_file() {
        return st.len().max(1);
    }
    if !st.is_dir() {
        return 1;
    }
    let mut total = 1u64;
    let mut stack = vec![path.to_path_buf()];
    while let Some(current) = stack.pop() {
        let it = match fs::read_dir(&current) {
            Ok(it) => it,
            Err(_) => continue,
        };
        for entry in it.flatten() {
            match entry.metadata() {
                Err(_) => total += 1,
                Ok(m) if m.is_dir() => {
                    total += 1;
                    stack.push(entry.path());
                }
                Ok(m) if m.is_file() => total += m.len().max(1),
                Ok(_) => total += 1,
            }
        }
    }
    total
}

// --------------------------------------------------------------------------
// copy engine

fn tmp_sibling(target: &Path) -> PathBuf {
    let mut name = OsString::from(".");
    name.push(basename(target));
    name.push(format!(".azog-{}.tmp", std::process::id()));
    dirname(target).join(name)
}

/// shutil.copystat(follow_symlinks=False) for a regular file or directory: times, xattrs, mode.
fn copystat(src: &Path, dst: &Path) -> Result<(), Oe> {
    let st = fs::symlink_metadata(src).map_err(|e| oe(e, src))?;
    sys::set_times(dst, (st.atime(), st.atime_nsec()), (st.mtime(), st.mtime_nsec())).map_err(|n| oe_errno(n, dst))?;
    sys::copy_xattrs(src, dst).map_err(|n| oe_errno(n, dst))?;
    fs::set_permissions(dst, fs::Permissions::from_mode(st.mode() & 0o7777)).map_err(|e| oe(e, dst))?;
    Ok(())
}

/// Copy data in 1 MiB chunks (copy_file_range, then read/write), checking cancellation between chunks.
fn copy_data(fin: &mut File, fout: &mut File, ctx: &mut Ctx) -> Result<(), Fail> {
    let (fi, fo) = (fin.as_raw_fd(), fout.as_raw_fd());
    let mut kernel = true;
    let mut buf: Vec<u8> = Vec::new();
    loop {
        ctx.check()?;
        if kernel {
            match sys::copy_range(fi, fo, CHUNK) {
                Ok(0) => kernel = false, // EOF, or a file the kernel cannot size: let read() decide
                Ok(n) => {
                    ctx.advance(n as u64);
                    continue;
                }
                Err(sys::EINTR) => continue,
                Err(n) if matches!(n, EXDEV | 38 | 22 | 95 | 1 | 9) => kernel = false,
                Err(n) => return Err(Fail::Os(oe_text(n, &sys::strerror(n)))),
            }
        }
        if buf.is_empty() {
            buf.resize(CHUNK, 0);
        }
        let n = match fin.read(&mut buf) {
            Ok(n) => n,
            Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
            Err(e) => return Err(Fail::Os(oe0(e))),
        };
        if n == 0 {
            return Ok(());
        }
        fout.write_all(&buf[..n]).map_err(oe0)?;
        ctx.advance(n as u64);
    }
}

fn copy_file_inner(src: &Path, dst: &Path, target: &Path, ctx: &mut Ctx, overwrite: bool, created: &mut bool) -> Result<(), Fail> {
    let mut fin = File::open(src).map_err(|e| oe(e, src))?;
    let mut opts = OpenOptions::new();
    opts.write(true);
    if overwrite {
        opts.create(true).truncate(true);
    } else {
        opts.create_new(true);
    }
    let mut fout = opts.open(target).map_err(|e| oe(e, target))?;
    *created = true;
    copy_data(&mut fin, &mut fout, ctx)?;
    drop(fin);
    drop(fout);
    copystat(src, target)?;
    if overwrite {
        fs::rename(target, dst).map_err(|e| oe2(e, target, dst))?;
        *created = false;
    }
    let size = fs::metadata(dst).map_err(|e| oe(e, dst))?.len();
    ctx.advance(if size == 0 { 1 } else { 0 });
    Ok(())
}

/// A partial result is removed on failure or cancellation.
fn copy_file(src: &Path, dst: &Path, ctx: &mut Ctx, overwrite: bool) -> Result<(), Fail> {
    ctx.current = lossy(src);
    let target = if overwrite { tmp_sibling(dst) } else { dst.to_path_buf() };
    let mut created = false;
    let r = copy_file_inner(src, dst, &target, ctx, overwrite, &mut created);
    if r.is_err() && created && lexists(&target) {
        let _ = fs::remove_file(&target);
    }
    r
}

type Copied = Vec<(PathBuf, bool)>;

fn copy_node_try(src: &Path, dst: &Path, ctx: &mut Ctx, overwrite: bool, mut copied: Option<&mut Copied>) -> Result<bool, Fail> {
    let st = fs::symlink_metadata(src).map_err(|e| oe(e, src))?;
    if st.file_type().is_symlink() {
        let link = fs::read_link(src).map_err(|e| oe(e, src))?;
        if overwrite && lexists(dst) {
            let tmp = tmp_sibling(dst);
            std::os::unix::fs::symlink(&link, &tmp).map_err(|e| oe2(e, &link, &tmp))?;
            if let Err(e) = fs::rename(&tmp, dst) {
                let _ = fs::remove_file(&tmp);
                return Err(oe2(e, &tmp, dst).into());
            }
        } else {
            std::os::unix::fs::symlink(&link, dst).map_err(|e| oe2(e, &link, dst))?;
        }
        ctx.advance(1);
        if let Some(c) = copied {
            c.push((src.to_path_buf(), false));
        }
        return Ok(true);
    }
    if st.is_file() {
        copy_file(src, dst, ctx, overwrite)?;
        if let Some(c) = copied {
            c.push((src.to_path_buf(), false));
        }
        return Ok(true);
    }
    if st.is_dir() {
        let mut ok = true;
        if is_real_dir(dst) {
            if !overwrite {
                return Err(oe_text(EEXIST, "File exists").with_file(dst).into());
            }
        } else {
            fs::create_dir(dst).map_err(|e| oe(e, dst))?;
        }
        ctx.advance(1);
        let children = match read_sorted(src) {
            Ok(c) => c,
            Err(e) => {
                ctx.error(src, &oe(e, src).msg);
                return Ok(false);
            }
        };
        for name in children {
            if !copy_node(&src.join(&name), &dst.join(&name), ctx, overwrite, copied.as_deref_mut())? {
                ok = false;
            }
        }
        let _ = copystat(src, dst);
        if let Some(c) = copied {
            c.push((src.to_path_buf(), true));
        }
        return Ok(ok);
    }
    ctx.error(src, "unsupported file type");
    ctx.advance(1);
    Ok(false)
}

impl Oe {
    fn with_file(mut self, p: &Path) -> Oe {
        self.msg.push_str(": ");
        self.msg.push_str(&py_repr(p.as_os_str()));
        self
    }
}

fn read_sorted(dir: &Path) -> io::Result<Vec<OsString>> {
    let mut names = Vec::new();
    for entry in fs::read_dir(dir)? {
        names.push(entry?.file_name());
    }
    names.sort();
    Ok(names)
}

/// Copy one node without following symlinks. Errors are reported, never raised (except
/// cancellation); Ok(true) when the whole subtree was copied.
fn copy_node(src: &Path, dst: &Path, ctx: &mut Ctx, overwrite: bool, copied: Option<&mut Copied>) -> Result<bool, Cancelled> {
    ctx.check()?;
    match copy_node_try(src, dst, ctx, overwrite, copied) {
        Ok(ok) => Ok(ok),
        Err(Fail::Cancelled) => Err(Cancelled),
        Err(Fail::Os(e)) => {
            ctx.error(src, &e.msg);
            Ok(false)
        }
    }
}

/// Delete only the source nodes that were really copied (post-order); directories only when empty.
fn remove_copied(copied: &Copied, ctx: &mut Ctx) -> bool {
    let mut clean = true;
    for (path, is_dir) in copied {
        let r = if *is_dir { fs::remove_dir(path) } else { fs::remove_file(path) };
        if let Err(e) = r {
            clean = false;
            let m = format!("copied but source not removed: {}", oe(e, path).msg);
            ctx.error(path, &m);
        }
    }
    clean
}

/// (target, overwrite), or None when the item is skipped.
fn resolve_target(src: &Path, dest: &Path, policy: &str, moving: bool) -> Option<(PathBuf, bool)> {
    let name = basename(src);
    let target = dest.join(&name);
    if !lexists(&target) {
        return Some((target, false));
    }
    if realpath(&dirname(src)) == realpath(dest) {
        if moving {
            return None;
        }
        return Some((dest.join(unique_name(dest, &name)), false));
    }
    match policy {
        "keepboth" => Some((dest.join(unique_name(dest, &name)), false)),
        "overwrite" => Some((target, true)),
        _ => None,
    }
}

/// Rename when possible, otherwise copy then delete the copied source nodes.
fn move_one(src: &Path, target: &Path, overwrite: bool, ctx: &mut Ctx) -> Result<bool, Cancelled> {
    let merge = overwrite && is_real_dir(target) && is_real_dir(src);
    if !merge {
        if let Err(e) = fs::rename(src, target) {
            if e.raw_os_error() != Some(EXDEV) {
                ctx.error(src, &oe2(e, src, target).msg);
                return Ok(false);
            }
        } else {
            return Ok(true);
        }
    }
    let before = ctx.errors;
    let existed = lexists(target);
    let mut copied: Copied = Vec::new();
    let ok = match copy_node(src, target, ctx, overwrite, Some(&mut copied)) {
        Ok(b) => b && ctx.errors == before,
        Err(c) => {
            if !existed && is_real_dir(target) {
                let _ = fs::remove_dir_all(target);
            }
            return Err(c);
        }
    };
    if !ok {
        return Ok(false);
    }
    Ok(remove_copied(&copied, ctx))
}

fn json_str(s: &str) -> String {
    let mut o = String::new();
    json::string(&mut o, s);
    o
}

fn moveback_undo(pairs: &[(PathBuf, PathBuf)]) -> String {
    let items: Vec<String> =
        pairs.iter().map(|(from, to)| format!("{{\"from\":{},\"to\":{}}}", json_str(&lossy(from)), json_str(&lossy(to)))).collect();
    format!("{{\"op\":\"moveback\",\"pairs\":[{}]}}", items.join(","))
}

fn str_list(v: Option<&Value>) -> Option<&Vec<Value>> {
    match v {
        Some(Value::Arr(a)) => Some(a),
        _ => None,
    }
}

fn transfer(req: &Value, moving: bool) -> Result<Done, Fatal> {
    let parsed = (|| -> Result<(Vec<PathBuf>, PathBuf), String> {
        let list = match str_list(req.get("sources")) {
            Some(l) if !l.is_empty() => l,
            _ => return Err("sources must be a non-empty list".into()),
        };
        let sources = list.iter().map(|s| require_abs(Some(s), "source")).collect::<Result<Vec<_>, _>>()?;
        let dest = require_abs(req.get("dest"), "dest")?;
        Ok((sources, dest))
    })();
    let (sources, dest) = match parsed {
        Ok(p) => p,
        Err(m) => return Ok(rejected(&m, "")),
    };
    let policy = match req.get("conflict").and_then(Value::as_str) {
        Some(p @ ("skip" | "keepboth" | "overwrite")) => p,
        _ => "skip",
    };
    if !is_dir(&dest) {
        return Ok(rejected("destination is not a directory", &lossy(&dest)));
    }
    for src in &sources {
        if basename(src).is_empty() {
            return Ok(rejected("cannot transfer the root directory", &lossy(src)));
        }
        if !lexists(src) {
            return Ok(rejected("source does not exist", &lossy(src)));
        }
        if is_real_dir(src) && inside(&dest, src) {
            return Ok(rejected("cannot place a folder inside itself", &lossy(src)));
        }
    }
    let mut costs = Vec::new();
    for src in &sources {
        if moving {
            match same_device(src, &dest) {
                Ok(true) => {
                    costs.push(1);
                    continue;
                }
                Ok(false) => {}
                Err(e) => return Err(Fatal(format!("{}: {}", exc_name(e.errno), e.msg))),
            }
        }
        costs.push(cost_of(src));
    }
    let mut ctx = Ctx::new(costs.iter().sum());
    ctx.progress(true);
    let mut pairs: Vec<(PathBuf, PathBuf)> = Vec::new();
    let mut merged = false; // a merge into an existing folder cannot be undone safely
    let run = (|| -> Result<(), Cancelled> {
        let mut cumulative = 0;
        for (src, cost) in sources.iter().zip(&costs) {
            ctx.check()?;
            cumulative += cost;
            ctx.current = lossy(src);
            match resolve_target(src, &dest, policy, moving) {
                None => {
                    ctx.settle(cumulative, Some(src.as_path()));
                    continue;
                }
                Some((target, overwrite)) => {
                    if moving {
                        if overwrite && is_real_dir(&target) {
                            merged = true;
                        }
                        if move_one(src, &target, overwrite, &mut ctx)? {
                            pairs.push((target, src.clone()));
                        }
                    } else {
                        copy_node(src, &target, &mut ctx, overwrite, None)?;
                    }
                    ctx.settle(cumulative, Some(src.as_path()));
                }
            }
        }
        Ok(())
    })();
    if run.is_err() {
        let undo = if !pairs.is_empty() && !merged { Some(moveback_undo(&pairs)) } else { None };
        return Ok(ctx.finish(true, undo, Res::Null));
    }
    ctx.done = ctx.total;
    ctx.progress(true);
    let undo = if moving && !pairs.is_empty() && !merged { Some(moveback_undo(&pairs)) } else { None };
    Ok(ctx.finish(false, undo, Res::Null))
}

fn run_moveback(req: &Value) -> Result<Done, Fatal> {
    let parsed = (|| -> Result<Vec<(PathBuf, PathBuf)>, String> {
        let list = str_list(req.get("pairs")).ok_or("pairs must be a list")?;
        let mut out = Vec::new();
        for p in list {
            if !matches!(p, Value::Obj(_)) {
                return Err(format!("'{}' object has no attribute 'get'", p.type_name()));
            }
            out.push((require_abs(p.get("from"), "from")?, require_abs(p.get("to"), "to")?));
        }
        Ok(out)
    })();
    let pairs = match parsed {
        Ok(p) => p,
        Err(m) => return Ok(rejected(&m, "")),
    };
    let mut ctx = Ctx::new(pairs.len() as u64);
    ctx.progress(true);
    let run = (|| -> Result<(), Cancelled> {
        for (index, (origin, target)) in pairs.iter().enumerate() {
            ctx.check()?;
            ctx.current = lossy(origin);
            if !lexists(origin) {
                ctx.error(origin, "item no longer exists");
            } else if lexists(target) {
                ctx.error(target, "destination already exists");
            } else {
                match fs::create_dir_all(dirname(target)) {
                    Err(e) => {
                        let m = oe(e, &dirname(target)).msg;
                        ctx.error(target, &m)
                    }
                    Ok(()) => {
                        move_one(origin, target, false, &mut ctx)?;
                    }
                }
            }
            ctx.settle(index as u64 + 1, None);
        }
        Ok(())
    })();
    Ok(ctx.finish(run.is_err(), None, Res::Null))
}

// --------------------------------------------------------------------------
// trash (FreeDesktop.org Trash specification, home trash)

fn home_dir() -> PathBuf {
    #[allow(deprecated)]
    std::env::home_dir().unwrap_or_else(|| PathBuf::from("/"))
}

fn env_dir(name: &str) -> Option<PathBuf> {
    std::env::var_os(name).filter(|v| !v.is_empty()).map(PathBuf::from)
}

fn trash_root() -> PathBuf {
    pathlib_norm(env_dir("XDG_DATA_HOME").unwrap_or_else(|| home_dir().join(".local/share"))).join("Trash")
}

fn mkdir_700(p: &Path) -> io::Result<()> {
    if is_dir(p) {
        return Ok(());
    }
    if let Some(parent) = p.parent() {
        fs::create_dir_all(parent)?;
    }
    match fs::DirBuilder::new().mode(0o700).create(p) {
        Err(e) if e.kind() == io::ErrorKind::AlreadyExists && is_dir(p) => Ok(()),
        r => r,
    }
}

fn trash_dirs() -> Result<(PathBuf, PathBuf), Oe> {
    let root = trash_root();
    let (files, info) = (root.join("files"), root.join("info"));
    for d in [&root, &files, &info] {
        mkdir_700(d).map_err(|e| oe(e, d))?;
    }
    Ok((files, info))
}

/// urllib.parse.quote(bytes, safe=...)
fn quote(bytes: &[u8], safe: &[u8]) -> String {
    let mut out = String::new();
    for &b in bytes {
        if b.is_ascii_alphanumeric() || b"_.-~".contains(&b) || safe.contains(&b) {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

fn trashinfo_text(original: &Path) -> String {
    format!("[Trash Info]\nPath={}\nDeletionDate={}\n", quote(original.as_os_str().as_bytes(), b"/"), sys::local_stamp())
}

/// Move path into the trash and return the trashed path; the source is only ever renamed.
fn trash_one(path: &Path, files: &Path, info: &Path) -> Result<String, Oe> {
    let name = basename(path);
    let mut n = 1;
    loop {
        let candidate = candidate_name(&name, n);
        n += 1;
        let mut info_name = candidate.clone();
        info_name.push(".trashinfo");
        let info_path = info.join(info_name);
        let target = files.join(&candidate);
        if lexists(&target) {
            continue;
        }
        let mut fp = match OpenOptions::new().write(true).create_new(true).mode(0o600).open(&info_path) {
            Ok(f) => f,
            Err(e) if e.kind() == io::ErrorKind::AlreadyExists => continue,
            Err(e) => return Err(oe(e, &info_path)),
        };
        let r = fp.write_all(trashinfo_text(path).as_bytes()).map_err(oe0).and_then(|_| {
            drop(fp);
            fs::rename(path, &target).map_err(|e| oe2(e, path, &target))
        });
        if let Err(e) = r {
            let _ = fs::remove_file(&info_path);
            return Err(e);
        }
        return Ok(lossy(&target));
    }
}

fn trash_with_gio(ctx: &Ctx, path: &Path) -> Result<Result<(), String>, Fail> {
    ctx.check()?;
    let mut child = Command::new("gio")
        .args(["trash", "--"])
        .arg(path)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|e| oe(e, Path::new("gio")))?;
    loop {
        if ctx.check().is_err() {
            let _ = child.kill();
            let _ = child.wait();
            return Err(Fail::Cancelled);
        }
        match child.try_wait() {
            Ok(Some(status)) => {
                let mut err = String::new();
                if let Some(mut s) = child.stderr.take() {
                    let _ = s.read_to_string(&mut err);
                }
                return Ok(if status.success() {
                    Ok(())
                } else {
                    let t = err.trim();
                    Err(if t.is_empty() { "gio trash failed".to_string() } else { t.to_string() })
                });
            }
            Ok(None) => std::thread::sleep(Duration::from_millis(20)),
            Err(e) => return Err(oe0(e).into()),
        }
    }
}

fn restore_undo(entries: &[(String, PathBuf)]) -> Option<String> {
    if entries.is_empty() {
        return None;
    }
    let items: Vec<String> = entries
        .iter()
        .map(|(t, o)| format!("{{\"trashed\":{},\"original\":{}}}", json_str(t), json_str(&lossy(o))))
        .collect();
    Some(format!("{{\"op\":\"restore\",\"entries\":[{}]}}", items.join(",")))
}

fn run_trash(req: &Value) -> Result<Done, Fatal> {
    let parsed = (|| -> Result<Vec<PathBuf>, String> {
        let list = match str_list(req.get("paths")) {
            Some(l) if !l.is_empty() => l,
            _ => return Err("paths must be a non-empty list".into()),
        };
        list.iter().map(|p| require_abs(Some(p), "path")).collect()
    })();
    let paths = match parsed {
        Ok(p) => p,
        Err(m) => return Ok(rejected(&m, "")),
    };
    let mut ctx = Ctx::new(paths.len() as u64);
    ctx.progress(true);
    let mut entries: Vec<(String, PathBuf)> = Vec::new();
    let (files, info) = match trash_dirs() {
        Ok(d) => d,
        Err(e) => return Ok(rejected(&format!("trash unavailable: {}", e.msg), "")),
    };
    let run = (|| -> Result<(), Cancelled> {
        for (index, path) in paths.iter().enumerate() {
            ctx.check()?;
            ctx.current = lossy(path);
            let one = (|| -> Result<(), Fail> {
                if !lexists(path) {
                    return Err(oe_text(ENOENT, "No such file or directory").into());
                }
                if inside(path, &trash_root()) {
                    return Err(oe_plain("already in the trash").into());
                }
                if same_device(path, &files)? {
                    entries.push((trash_one(path, &files, &info)?, path.clone()));
                } else if let Err(m) = trash_with_gio(&ctx, path)? {
                    return Err(oe_plain(&m).into());
                }
                Ok(())
            })();
            match one {
                Ok(()) => {}
                Err(Fail::Cancelled) => return Err(Cancelled),
                Err(Fail::Os(e)) => ctx.error(path, &e.msg),
            }
            ctx.settle(index as u64 + 1, None);
        }
        Ok(())
    })();
    let cancelled = run.is_err();
    Ok(ctx.finish(cancelled, restore_undo(&entries), Res::Null))
}

fn run_restore(req: &Value) -> Result<Done, Fatal> {
    let parsed = (|| -> Result<Vec<(PathBuf, PathBuf)>, String> {
        let list = match str_list(req.get("entries")) {
            Some(l) if !l.is_empty() => l,
            _ => return Err("entries must be a non-empty list".into()),
        };
        let mut out = Vec::new();
        for e in list {
            if !matches!(e, Value::Obj(_)) {
                return Err(format!("'{}' object has no attribute 'get'", e.type_name()));
            }
            out.push((require_abs(e.get("trashed"), "trashed")?, require_abs(e.get("original"), "original")?));
        }
        Ok(out)
    })();
    let entries = match parsed {
        Ok(p) => p,
        Err(m) => return Ok(rejected(&m, "")),
    };
    let mut ctx = Ctx::new(entries.len() as u64);
    ctx.progress(true);
    let mut restored: Vec<String> = Vec::new();
    let run = (|| -> Result<(), Cancelled> {
        for (index, (trashed, original)) in entries.iter().enumerate() {
            ctx.check()?;
            ctx.current = lossy(trashed);
            let one = (|| -> Result<(), Oe> {
                if !lexists(trashed) {
                    return Err(oe_text(ENOENT, "item is no longer in the trash"));
                }
                let parent = dirname(original);
                fs::create_dir_all(&parent).map_err(|e| oe(e, &parent))?;
                let mut target = original.clone();
                if lexists(&target) {
                    target = parent.join(unique_name(&parent, &basename(original)));
                }
                fs::rename(trashed, &target).map_err(|e| oe2(e, trashed, &target))?;
                restored.push(lossy(&target));
                forget_trashinfo(trashed);
                Ok(())
            })();
            if let Err(e) = one {
                ctx.error(trashed, &e.msg);
            }
            ctx.settle(index as u64 + 1, None);
        }
        Ok(())
    })();
    let cancelled = run.is_err();
    Ok(ctx.finish(cancelled, None, Res::List(restored)))
}

/// Remove the .trashinfo of an entry we just restored (our own bookkeeping only).
fn forget_trashinfo(trashed: &Path) {
    let files_dir = dirname(trashed);
    if basename(&files_dir) != OsStr::new("files") {
        return;
    }
    let mut name = basename(trashed);
    name.push(".trashinfo");
    let _ = fs::remove_file(dirname(&files_dir).join("info").join(name));
}

// --------------------------------------------------------------------------
// rename / mkdir / conflicts / thumbnails

fn run_rename(req: &Value) -> Result<Done, Fatal> {
    let parsed = require_abs(req.get("path"), "path").and_then(|p| require_name(req.get("name")).map(|n| (p, n)));
    let (path, name) = match parsed {
        Ok(p) => p,
        Err(m) => return Ok(rejected(&m, "")),
    };
    let mut ctx = Ctx::new(1);
    let target = dirname(&path).join(&name);
    let old = basename(&path);
    let r = (|| -> Result<Option<Done>, Oe> {
        if !lexists(&path) {
            return Err(oe_text(ENOENT, "No such file or directory"));
        }
        if name == old {
            return Ok(Some(ctx.finish(false, None, Res::Str(lossy(&path)))));
        }
        if lexists(&target) {
            return Err(oe_text(EEXIST, "a file with that name already exists"));
        }
        fs::rename(&path, &target).map_err(|e| oe2(e, &path, &target))?;
        Ok(None)
    })();
    match r {
        Ok(Some(d)) => Ok(d),
        Err(e) => {
            ctx.error(&path, &e.msg);
            Ok(ctx.finish(false, None, Res::Null))
        }
        Ok(None) => {
            let undo = format!(
                "{{\"op\":\"rename\",\"path\":{},\"name\":{}}}",
                json_str(&lossy(&target)),
                json_str(&old.to_string_lossy())
            );
            Ok(ctx.finish(false, Some(undo), Res::Str(lossy(&target))))
        }
    }
}

fn run_mkdir(req: &Value) -> Result<Done, Fatal> {
    let parsed = require_abs(req.get("parent"), "parent").and_then(|p| require_name(req.get("name")).map(|n| (p, n)));
    let (parent, name) = match parsed {
        Ok(p) => p,
        Err(m) => return Ok(rejected(&m, "")),
    };
    let mut ctx = Ctx::new(1);
    let target = parent.join(&name);
    if let Err(e) = fs::create_dir(&target) {
        ctx.error(&target, &oe(e, &target).msg);
        return Ok(ctx.finish(false, None, Res::Null));
    }
    Ok(ctx.finish(false, None, Res::Str(lossy(&target))))
}

fn run_conflicts(req: &Value) -> Result<Done, Fatal> {
    let parsed = (|| -> Result<Vec<String>, String> {
        let list = str_list(req.get("sources")).ok_or("sources must be a list")?;
        let dest = require_abs(req.get("dest"), "dest")?;
        plan_conflicts(list, &dest)
    })();
    match parsed {
        Ok(names) => Ok(Ctx::new(0).finish(false, None, Res::List(names))),
        Err(m) => Ok(rejected(&m, "")),
    }
}

/// int(size) for the scalar types a request can carry.
fn int_size(v: Option<&Value>) -> Option<i64> {
    match v {
        None => Some(128),
        Some(Value::Int(i)) => Some(*i),
        Some(Value::Big(_)) => Some(i64::MAX),
        Some(Value::Bool(b)) => Some(*b as i64),
        Some(Value::Float(f)) if f.is_finite() => Some(*f as i64),
        Some(Value::Str(s)) => s.trim().parse().ok(),
        _ => None,
    }
}

/// FreeDesktop thumbnail via ffmpegthumbnailer; the png path or None.
fn thumb_video(path: Option<&Value>, size: Option<&Value>) -> Option<String> {
    let path = require_abs(path, "path").ok()?;
    let size = int_size(size)?;
    let src_mtime = fs::metadata(&path).ok()?.modified().ok()?;
    let uri = [b"file://".to_vec(), quote(path.as_os_str().as_bytes(), b"/!$&'()*+,;=:@~").into_bytes()].concat();
    let digest = md5::md5_hex(&uri);
    let base = pathlib_norm(env_dir("XDG_CACHE_HOME").unwrap_or_else(|| home_dir().join(".cache")));
    let folder = base.join("thumbnails").join(if size <= 128 { "normal" } else { "large" });
    let out = folder.join(format!("{digest}.png"));
    if let Ok(m) = fs::metadata(&out) {
        if m.modified().map(|t| t >= src_mtime).unwrap_or(false) {
            return Some(lossy(&out));
        }
    }
    if mkdir_700(&folder).is_err() {
        return None;
    }
    let tmp = folder.join(format!(".{digest}.{}.tmp.png", std::process::id()));
    let mut child = Command::new("ffmpegthumbnailer")
        .arg("-i")
        .arg(&path)
        .arg("-o")
        .arg(&tmp)
        .arg("-s")
        .arg(size.to_string())
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .ok()?;
    let started = Instant::now();
    let status = loop {
        match child.try_wait() {
            Ok(Some(s)) => break Some(s),
            Ok(None) if started.elapsed() < Duration::from_secs(30) => std::thread::sleep(Duration::from_millis(10)),
            _ => {
                let _ = child.kill();
                let _ = child.wait();
                break None;
            }
        }
    };
    let good = status.map(|s| s.success()).unwrap_or(false) && fs::metadata(&tmp).map(|m| m.len() > 0).unwrap_or(false);
    if good && fs::rename(&tmp, &out).is_ok() {
        return Some(lossy(&out));
    }
    let _ = fs::remove_file(&tmp);
    None
}

fn run_thumb(req: &Value) -> Result<Done, Fatal> {
    let result = match thumb_video(req.get("path"), req.get("size")) {
        Some(p) => Res::Str(p),
        None => Res::Null,
    };
    Ok(Done { ok: true, cancelled: false, undo: None, result })
}

// --------------------------------------------------------------------------

const OPS: [&str; 9] = ["conflicts", "copy", "move", "moveback", "trash", "restore", "rename", "mkdir", "thumb"];

fn run(op: &str, req: &Value) -> Result<Done, Fatal> {
    match op {
        "conflicts" => run_conflicts(req),
        "copy" => transfer(req, false),
        "move" => transfer(req, true),
        "moveback" => run_moveback(req),
        "trash" => run_trash(req),
        "restore" => run_restore(req),
        "rename" => run_rename(req),
        "mkdir" => run_mkdir(req),
        _ => run_thumb(req),
    }
}

/// "Expecting value: char 0" -> Python's "Expecting value: line 1 column 1 (char 0)".
fn py_json_error(msg: &str) -> String {
    match msg.rsplit_once(": char ") {
        Some((what, n)) => match n.parse::<usize>() {
            Ok(i) => format!("{what}: line 1 column {} (char {i})", i + 1),
            Err(_) => msg.to_string(),
        },
        None => msg.to_string(),
    }
}

fn main() {
    sys::install_signals();
    let op = std::env::args_os().nth(1).map(|s| s.to_string_lossy().into_owned()).unwrap_or_default();
    if !OPS.contains(&op.as_str()) {
        emit_done(&rejected(&format!("unknown op: {op}"), ""));
        std::process::exit(2);
    }
    let mut line = Vec::new();
    let _ = io::stdin().lock().read_until(b'\n', &mut line);
    let text = String::from_utf8_lossy(&line).into_owned();
    let req = match json::parse(&text) {
        Ok(v @ Value::Obj(_)) => v,
        Ok(_) => {
            emit_done(&rejected("invalid request: request must be an object", ""));
            std::process::exit(2);
        }
        Err(m) => {
            emit_done(&rejected(&format!("invalid request: {}", py_json_error(&m)), ""));
            std::process::exit(2);
        }
    };
    match std::panic::catch_unwind(|| run(&op, &req)) {
        Ok(Ok(done)) => emit_done(&done),
        Ok(Err(Fatal(m))) => {
            emit_done(&rejected(&m, ""));
            std::process::exit(1);
        }
        Err(_) => {
            emit_done(&rejected("panic: internal error", ""));
            std::process::exit(1);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn s(v: &str) -> Value {
        Value::Str(v.to_string())
    }

    #[test]
    fn md5_vectors() {
        assert_eq!(md5::md5_hex(b""), "d41d8cd98f00b204e9800998ecf8427e");
        assert_eq!(md5::md5_hex(b"abc"), "900150983cd24fb0d6963f7d28e17f72");
        assert_eq!(
            md5::md5_hex(b"12345678901234567890123456789012345678901234567890123456789012345678901234567890"),
            "57edf4a22be3c955ac49da2e2107b67a"
        );
        assert_eq!(md5::md5_hex(b"The quick brown fox jumps over the lazy dog"), "9e107d9d372bb6826bd81d3542a419d6");
    }

    #[test]
    fn split_and_candidates() {
        assert_eq!(split_name(b"a.tar.gz"), (&b"a.tar"[..], &b".gz"[..]));
        assert_eq!(split_name(b".bashrc"), (&b".bashrc"[..], &b""[..]));
        assert_eq!(split_name(b"..a"), (&b"..a"[..], &b""[..]));
        assert_eq!(split_name(b"noext"), (&b"noext"[..], &b""[..]));
        assert_eq!(split_name(b"a."), (&b"a"[..], &b"."[..]));
        assert_eq!(candidate_name(OsStr::new("a.txt"), 1), OsString::from("a.txt"));
        assert_eq!(candidate_name(OsStr::new("a.txt"), 2), OsString::from("a (2).txt"));
        assert_eq!(candidate_name(OsStr::new(".bashrc"), 3), OsString::from(".bashrc (3)"));
    }

    #[test]
    fn unique_name_skips_existing() {
        let dir = std::env::temp_dir().join(format!("azog-fh-unique-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join("a.txt"), b"").unwrap();
        fs::write(dir.join("a (2).txt"), b"").unwrap();
        std::os::unix::fs::symlink("nowhere", dir.join("a (3).txt")).unwrap();
        assert_eq!(unique_name(&dir, OsStr::new("a.txt")), OsString::from("a (4).txt"));
        assert_eq!(unique_name(&dir, OsStr::new("b.txt")), OsString::from("b.txt"));
        fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn require_abs_rules() {
        assert_eq!(require_abs(Some(&s("/a/b//")), "path").unwrap(), PathBuf::from("/a/b"));
        assert_eq!(require_abs(Some(&s("//")), "path").unwrap(), PathBuf::from("/"));
        assert_eq!(require_abs(Some(&s("rel")), "source").unwrap_err(), "source must be an absolute path");
        assert_eq!(require_abs(Some(&s("")), "path").unwrap_err(), "path must be an absolute path");
        assert_eq!(require_abs(None, "dest").unwrap_err(), "dest must be an absolute path");
        assert_eq!(require_abs(Some(&Value::Int(3)), "path").unwrap_err(), "path must be an absolute path");
        assert_eq!(require_abs(Some(&s("/a/\0b")), "path").unwrap_err(), "path must be an absolute path");
        assert_eq!(require_abs(Some(&s("/a/..")), "path").unwrap_err(), "path may not end in '.' or '..'");
        assert_eq!(require_abs(Some(&s("/a/./")), "path").unwrap_err(), "path may not end in '.' or '..'");
        assert!(require_name(Some(&s("a/b"))).is_err());
        assert!(require_name(Some(&s(".."))).is_err());
        assert!(require_name(Some(&s("ok"))).is_ok());
    }

    #[test]
    fn os_path_helpers() {
        assert_eq!(dirname(Path::new("/a/b")), PathBuf::from("/a"));
        assert_eq!(dirname(Path::new("/a")), PathBuf::from("/"));
        assert_eq!(dirname(Path::new("/a//b")), PathBuf::from("/a"));
        assert_eq!(basename(Path::new("/a/b")), OsString::from("b"));
        assert_eq!(basename(Path::new("/")), OsString::from(""));
        assert_eq!(quote(b"/a b/\xc3\xa9~", b"/"), "/a%20b/%C3%A9~");
    }
}
