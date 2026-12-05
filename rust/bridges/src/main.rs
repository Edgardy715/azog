//! isla-bridges: Rust ports of the Python bridges that Quickshell spawns.
//! Usage: isla-bridges artwork-palette SOURCE
//!        isla-bridges theme-wallpaper ROOT [--download THEME ID URL | --local-index]
//!        isla-bridges device-storage
mod palette;
mod storage;
mod util;
mod wallpaper;

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let rest = args.get(1..).unwrap_or_default();
    let code = match args.first().map(String::as_str) {
        Some("artwork-palette") => palette::run(rest),
        Some("theme-wallpaper") => wallpaper::run(rest),
        Some("device-storage") => storage::run(rest),
        Some("child-exec") => storage::child_exec(rest),
        _ => {
            eprintln!("usage: isla-bridges artwork-palette|theme-wallpaper|device-storage ...");
            2
        }
    };
    std::process::exit(code);
}
