//! The few libc calls std does not expose. Linux/glibc, 64-bit.
use std::ffi::{CStr, CString};
use std::os::raw::{c_char, c_int, c_long, c_void};
use std::os::unix::ffi::OsStrExt;
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};

pub static CANCEL: AtomicBool = AtomicBool::new(false);

extern "C" fn on_signal(_: c_int) {
    CANCEL.store(true, Ordering::SeqCst);
}

#[repr(C)]
struct Timespec {
    sec: i64,
    nsec: i64,
}

#[repr(C)]
struct Tm {
    sec: c_int,
    min: c_int,
    hour: c_int,
    mday: c_int,
    mon: c_int,
    year: c_int,
    wday: c_int,
    yday: c_int,
    isdst: c_int,
    gmtoff: c_long,
    zone: *const c_char,
}

extern "C" {
    fn signal(sig: c_int, handler: usize) -> usize;
    fn copy_file_range(fd_in: c_int, off_in: *mut i64, fd_out: c_int, off_out: *mut i64, len: usize, flags: u32) -> isize;
    fn utimensat(dirfd: c_int, path: *const c_char, times: *const Timespec, flags: c_int) -> c_int;
    fn __xpg_strerror_r(errnum: c_int, buf: *mut c_char, len: usize) -> c_int;
    fn time(t: *mut i64) -> i64;
    fn localtime_r(t: *const i64, out: *mut Tm) -> *mut Tm;
    fn llistxattr(path: *const c_char, list: *mut c_char, size: usize) -> isize;
    fn lgetxattr(path: *const c_char, name: *const c_char, value: *mut c_void, size: usize) -> isize;
    fn lsetxattr(path: *const c_char, name: *const c_char, value: *const c_void, size: usize, flags: c_int) -> c_int;
}

pub const EINTR: i32 = 4;
pub const EPERM: i32 = 1;
pub const EACCES: i32 = 13;
pub const EINVAL: i32 = 22;
pub const ENODATA: i32 = 61;
pub const ENOTSUP: i32 = 95;

/// SIGTERM / SIGINT only raise the cancellation flag, like the Python handler.
pub fn install_signals() {
    unsafe {
        signal(15, on_signal as *const () as usize);
        signal(2, on_signal as *const () as usize);
    }
}

fn last_errno() -> i32 {
    std::io::Error::last_os_error().raw_os_error().unwrap_or(0)
}

fn cpath(p: &Path) -> Result<CString, i32> {
    CString::new(p.as_os_str().as_bytes()).map_err(|_| EINVAL)
}

pub fn copy_range(fd_in: i32, fd_out: i32, len: usize) -> Result<usize, i32> {
    let n = unsafe { copy_file_range(fd_in, std::ptr::null_mut(), fd_out, std::ptr::null_mut(), len, 0) };
    if n < 0 {
        Err(last_errno())
    } else {
        Ok(n as usize)
    }
}

pub fn set_times(path: &Path, atime: (i64, i64), mtime: (i64, i64)) -> Result<(), i32> {
    let c = cpath(path)?;
    let ts = [Timespec { sec: atime.0, nsec: atime.1 }, Timespec { sec: mtime.0, nsec: mtime.1 }];
    if unsafe { utimensat(-100, c.as_ptr(), ts.as_ptr(), 0) } == 0 {
        Ok(())
    } else {
        Err(last_errno())
    }
}

pub fn strerror(n: i32) -> String {
    let mut buf = [0 as c_char; 256];
    unsafe {
        __xpg_strerror_r(n, buf.as_mut_ptr(), buf.len());
        CStr::from_ptr(buf.as_ptr()).to_string_lossy().into_owned()
    }
}

pub fn local_stamp() -> String {
    let mut t = 0i64;
    let mut tm: Tm = unsafe { std::mem::zeroed() };
    unsafe {
        time(&mut t);
        localtime_r(&t, &mut tm);
    }
    format!(
        "{:04}-{:02}-{:02}T{:02}:{:02}:{:02}",
        tm.year + 1900,
        tm.mon + 1,
        tm.mday,
        tm.hour,
        tm.min,
        tm.sec
    )
}

/// Like shutil._copyxattr(follow_symlinks=False): quiet where the filesystem has no xattrs.
pub fn copy_xattrs(src: &Path, dst: &Path) -> Result<(), i32> {
    let s = cpath(src)?;
    let d = cpath(dst)?;
    let mut names = vec![0u8; 0];
    loop {
        let need = unsafe { llistxattr(s.as_ptr(), std::ptr::null_mut(), 0) };
        if need < 0 {
            let e = last_errno();
            return if matches!(e, ENOTSUP | ENODATA | EINVAL) { Ok(()) } else { Err(e) };
        }
        if need == 0 {
            return Ok(());
        }
        names.resize(need as usize, 0);
        let got = unsafe { llistxattr(s.as_ptr(), names.as_mut_ptr() as *mut c_char, names.len()) };
        if got < 0 {
            let e = last_errno();
            if e == 34 {
                continue; // ERANGE: the list grew, ask again
            }
            return if matches!(e, ENOTSUP | ENODATA | EINVAL) { Ok(()) } else { Err(e) };
        }
        names.truncate(got as usize);
        break;
    }
    for name in names.split(|&b| b == 0).filter(|n| !n.is_empty()) {
        let cname = match CString::new(name) {
            Ok(c) => c,
            Err(_) => continue,
        };
        let r: Result<(), i32> = (|| {
            let mut value = vec![0u8; 256];
            loop {
                let n = unsafe { lgetxattr(s.as_ptr(), cname.as_ptr(), value.as_mut_ptr() as *mut c_void, value.len()) };
                if n < 0 {
                    let e = last_errno();
                    if e == 34 {
                        let want = unsafe { lgetxattr(s.as_ptr(), cname.as_ptr(), std::ptr::null_mut(), 0) };
                        if want < 0 {
                            return Err(last_errno());
                        }
                        value.resize(want as usize + 1, 0);
                        continue;
                    }
                    return Err(e);
                }
                value.truncate(n as usize);
                break;
            }
            if unsafe { lsetxattr(d.as_ptr(), cname.as_ptr(), value.as_ptr() as *const c_void, value.len(), 0) } != 0 {
                return Err(last_errno());
            }
            Ok(())
        })();
        if let Err(e) = r {
            if !matches!(e, EPERM | ENOTSUP | ENODATA | EINVAL | EACCES) {
                return Err(e);
            }
        }
    }
    Ok(())
}
