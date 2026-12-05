//! The few libc calls std does not expose. Linux/glibc, 64-bit.
use std::ffi::{CStr, CString};
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
use std::os::raw::{c_char, c_int, c_long, c_void};

#[repr(C)]
struct StatVfs {
    f_bsize: u64,
    f_frsize: u64,
    f_blocks: u64,
    f_bfree: u64,
    f_bavail: u64,
    f_files: u64,
    f_ffree: u64,
    f_favail: u64,
    f_fsid: u64,
    f_flag: u64,
    f_namemax: u64,
    spare: [i32; 6],
}

#[repr(C)]
struct Passwd {
    pw_name: *const c_char,
    pw_passwd: *const c_char,
    pw_uid: u32,
    pw_gid: u32,
    pw_gecos: *const c_char,
    pw_dir: *const c_char,
    pw_shell: *const c_char,
}

#[repr(C)]
struct Dirent {
    d_ino: u64,
    d_off: i64,
    d_reclen: u16,
    d_type: u8,
    d_name: [u8; 256],
}

#[repr(C)]
struct Timespec {
    sec: i64,
    nsec: i64,
}

extern "C" {
    fn getuid() -> u32;
    fn getppid() -> c_int;
    fn sysconf(name: c_int) -> c_long;
    fn syscall(number: c_long, ...) -> c_long;
    fn statvfs(path: *const c_char, buf: *mut StatVfs) -> c_int;
    fn prctl(option: c_int, a2: u64, a3: u64, a4: u64, a5: u64) -> c_int;
    fn uname(buf: *mut u8) -> c_int;
    fn getpwuid_r(uid: u32, pwd: *mut Passwd, buf: *mut c_char, len: usize, res: *mut *mut Passwd) -> c_int;
    fn clock_gettime(clk: c_int, ts: *mut Timespec) -> c_int;
    fn opendir(path: *const c_char) -> *mut c_void;
    fn readdir(d: *mut c_void) -> *mut Dirent;
    fn closedir(d: *mut c_void) -> c_int;
}

pub fn get_uid() -> u32 {
    unsafe { getuid() }
}
pub fn parent_pid() -> i64 {
    unsafe { getppid() as i64 }
}
pub fn clk_tck() -> i64 {
    unsafe { sysconf(2) }.max(1) as i64
}
pub fn page_size() -> i64 {
    unsafe { sysconf(30) }.max(1) as i64
}
pub fn online_cpus() -> usize {
    (unsafe { sysconf(84) }).max(1) as usize
}

/// Like process_lifetime.die_with_parent: SIGKILL us if the owner dies; exit(1) if that cannot be set.
pub fn die_with_parent() {
    let expected = parent_pid();
    if unsafe { prctl(1, 9, 0, 0, 0) } != 0 || parent_pid() != expected {
        std::process::exit(1);
    }
}

/// Pin before validating /proc identity; Linux pidfd syscalls share numbers on 64-bit targets.
pub fn open_pidfd(pid: i64) -> Result<OwnedFd, i32> {
    let fd = unsafe { syscall(434, pid as c_int, 0u32) };
    if fd < 0 {
        Err(std::io::Error::last_os_error().raw_os_error().unwrap_or(0))
    } else {
        Ok(unsafe { OwnedFd::from_raw_fd(fd as c_int) })
    }
}

pub fn signal_pidfd(fd: &OwnedFd, sig: i32) -> Result<(), i32> {
    if unsafe { syscall(424, fd.as_raw_fd(), sig, std::ptr::null::<c_void>(), 0u32) } == 0 {
        Ok(())
    } else {
        Err(std::io::Error::last_os_error().raw_os_error().unwrap_or(0))
    }
}

/// Async-signal-safe child setup, also checking the pre-fork parent identity.
pub fn guard_child(expected: i64) -> std::io::Result<()> {
    if unsafe { prctl(1, 9, 0, 0, 0) } != 0 {
        return Err(std::io::Error::last_os_error());
    }
    if parent_pid() != expected {
        return Err(std::io::Error::from_raw_os_error(3));
    }
    Ok(())
}

/// (total, used, available) in bytes.
pub fn fs_usage(path: &str) -> Option<(i64, i64, i64)> {
    let c = CString::new(path).ok()?;
    let mut s: StatVfs = unsafe { std::mem::zeroed() };
    if unsafe { statvfs(c.as_ptr(), &mut s) } != 0 {
        return None;
    }
    let fr = s.f_frsize as i64;
    Some((
        (s.f_blocks as i64).wrapping_mul(fr),
        (s.f_blocks as i64 - s.f_bfree as i64).wrapping_mul(fr),
        (s.f_bavail as i64).wrapping_mul(fr),
    ))
}

pub fn kernel_release() -> String {
    let mut buf = [0u8; 390];
    if unsafe { uname(buf.as_mut_ptr()) } != 0 {
        return String::new();
    }
    let rel = &buf[130..195];
    let end = rel.iter().position(|&b| b == 0).unwrap_or(rel.len());
    String::from_utf8_lossy(&rel[..end]).into_owned()
}

pub fn passwd_name(uid: u32) -> Option<String> {
    let mut pwd: Passwd = unsafe { std::mem::zeroed() };
    let mut buf = vec![0 as c_char; 4096];
    let mut res: *mut Passwd = std::ptr::null_mut();
    let rc = unsafe { getpwuid_r(uid, &mut pwd, buf.as_mut_ptr(), buf.len(), &mut res) };
    if rc != 0 || res.is_null() || pwd.pw_name.is_null() {
        return None;
    }
    Some(unsafe { CStr::from_ptr(pwd.pw_name) }.to_string_lossy().into_owned())
}

/// CPU seconds used by this process (all threads).
pub fn process_cpu_seconds() -> f64 {
    let mut ts = Timespec { sec: 0, nsec: 0 };
    if unsafe { clock_gettime(2, &mut ts) } != 0 {
        return 0.0;
    }
    ts.sec as f64 + ts.nsec as f64 * 1e-9
}

/// Calls `f` with every entry name of a directory, without allocating per entry.
pub fn for_each_entry(path: &str, mut f: impl FnMut(&[u8])) -> bool {
    let c = match CString::new(path) {
        Ok(c) => c,
        Err(_) => return false,
    };
    let d = unsafe { opendir(c.as_ptr()) };
    if d.is_null() {
        return false;
    }
    loop {
        let e = unsafe { readdir(d) };
        if e.is_null() {
            break;
        }
        let name = unsafe { CStr::from_ptr((*e).d_name.as_ptr() as *const c_char) };
        f(name.to_bytes());
    }
    unsafe { closedir(d) };
    true
}
