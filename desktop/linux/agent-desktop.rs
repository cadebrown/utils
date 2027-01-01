//! A virtual Wayland session. All compositor paths are pinned at build time.
use std::env;
use std::ffi::OsString;
use std::fs;
use std::io::{self, IsTerminal, Read, Write};
use std::net::Shutdown;
use std::os::unix::fs::{DirBuilderExt, FileTypeExt, MetadataExt};
use std::os::unix::net::UnixStream;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command};
use std::thread;
use std::time::{Duration, Instant};

const USAGE: &str = "agent-desktop start NAME [--view-only] [--demo]
agent-desktop status|socket|connect|stop NAME
agent-desktop run NAME -- PROGRAM [ARG ...]

Starts a private, disposable desktop under the current Linux user.
All programs still run with the same user's file access and privileges.
Save work outside the temporary desktop home before stopping.";
const CONFIG: &str = r#"
xwayland-satellite { off; }
hotkey-overlay { skip-at-startup; }
animations { off; }
workspace "1"
workspace "2"
workspace "3"
binds {
    Mod+Left { focus-column-left; }
    Mod+Right { focus-column-right; }
    Mod+1 { focus-workspace 1; }
    Mod+2 { focus-workspace 2; }
    Mod+3 { focus-workspace 3; }
}
"#;

fn valid(name: &str) -> bool {
    (1..=24).contains(&name.len())
        && name.as_bytes()[0].is_ascii_lowercase()
        && name
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-')
}

fn private(path: &Path, uid: u32) -> io::Result<()> {
    let m = path.symlink_metadata()?;
    if !m.is_dir() || m.uid() != uid || m.mode() & 0o777 != 0o700 {
        return Err(io::Error::other(
            "expected a private, owner-only runtime directory",
        ));
    }
    Ok(())
}

fn socket(path: &Path) -> bool {
    path.symlink_metadata()
        .is_ok_and(|m| m.file_type().is_socket())
}

// Only accept the ordinary Wayland display and the corresponding niri instance.
// Never inherit a desktop socket or guess an external display.
fn endpoints(dir: &Path, pid: u32) -> io::Result<Option<(String, PathBuf)>> {
    for entry in fs::read_dir(dir)? {
        let entry = entry?;
        let name = entry.file_name();
        let Some(n) = name.to_str().and_then(|s| s.strip_prefix("wayland-")) else {
            continue;
        };
        if n.parse::<u32>().is_err() {
            continue;
        }
        let display = format!("wayland-{n}");
        let ipc = dir.join(format!("niri.{display}.{pid}.sock"));
        if socket(&entry.path()) && socket(&ipc) {
            return Ok(Some((display, ipc)));
        }
    }
    Ok(None)
}

fn clean(dir: &Path, exe: &Path) -> Command {
    let home = dir.join("home");
    let bus = format!("unix:path={}/no-bus", dir.display());
    let mut c = Command::new(exe);
    c.current_dir(&home)
        .env_clear()
        .env("HOME", &home)
        .env("PATH", &home)
        .env("LANG", "C.UTF-8")
        .env("TMPDIR", dir.join("tmp"))
        .env("XDG_RUNTIME_DIR", dir)
        .env("XDG_CONFIG_HOME", home.join(".config"))
        .env("XDG_STATE_HOME", home.join(".local/state"))
        .env("XDG_CACHE_HOME", home.join(".cache"))
        .env("XDG_DATA_HOME", home.join(".local/share"))
        .env("XDG_CONFIG_DIRS", &home)
        .env("XDG_DATA_DIRS", &home)
        .env("DBUS_SESSION_BUS_ADDRESS", &bus)
        .env("DBUS_SYSTEM_BUS_ADDRESS", &bus)
        .env("NIRI_DISABLE_SYSTEM_MANAGER_NOTIFY", "1")
        .env("LIBGL_ALWAYS_SOFTWARE", "1")
        .env("GALLIUM_DRIVER", "llvmpipe")
        .env("LP_NUM_THREADS", "2")
        .env(
            "__EGL_VENDOR_LIBRARY_FILENAMES",
            concat!(env!("MESA"), "/share/glvnd/egl_vendor.d/50_mesa.json"),
        )
        .env("LIBGL_DRIVERS_PATH", concat!(env!("MESA"), "/lib/dri"));
    c
}

fn pause(deadline: Instant) -> io::Result<()> {
    if Instant::now() >= deadline {
        return Err(io::Error::new(
            io::ErrorKind::TimedOut,
            "desktop did not become ready",
        ));
    }
    thread::sleep(Duration::from_millis(100));
    Ok(())
}

fn live(child: &mut Child, name: &str) -> io::Result<()> {
    if let Some(status) = child.try_wait()? {
        return Err(io::Error::other(format!("{name} exited ({status})")));
    }
    Ok(())
}

// Called only by the transient service. Its cgroup owns the three backend
// processes. systemd stops them and removes RuntimeDirectory on any exit.
fn serve(dir: &Path, view: bool, demo: bool) -> io::Result<()> {
    if env::var_os("RUNTIME_DIRECTORY").as_deref() != Some(dir.as_os_str())
        || fs::read_dir(dir)?.next().is_some()
    {
        return Err(io::Error::other("expected a fresh service directory"));
    }
    for sub in ["home", "tmp"] {
        fs::DirBuilder::new().mode(0o700).create(dir.join(sub))?;
    }
    let cfg = dir.join("config.kdl");
    fs::write(&cfg, CONFIG)?;
    let niri = Path::new(env!("NIRI"));
    if !clean(dir, niri)
        .args(["validate", "-c"])
        .arg(&cfg)
        .status()?
        .success()
    {
        return Err(io::Error::other("invalid virtual display configuration"));
    }
    let deadline = Instant::now() + Duration::from_secs(15);
    let weston = Path::new(env!("WESTON"));
    let mut output = clean(dir, weston)
        .args([
            "--backend=headless",
            "--renderer=pixman",
            "--shell=kiosk",
            "--no-config",
            "--socket=outer",
            "--width=1280",
            "--height=720",
            "--fake-seat",
            "--idle-time=0",
        ])
        .spawn()?;
    while !socket(&dir.join("outer")) {
        live(&mut output, "Weston")?;
        pause(deadline)?;
    }
    let mut wm = clean(dir, niri)
        .env("WAYLAND_DISPLAY", "outer")
        .arg("-c")
        .arg(&cfg)
        .spawn()?;
    let (display, ipc) = loop {
        live(&mut wm, "niri")?;
        if let Some(ep) = endpoints(dir, wm.id())? {
            break ep;
        }
        pause(deadline)?;
    };
    let mut server = clean(dir, Path::new(env!("WAYVNC")));
    server
        .env("WAYLAND_DISPLAY", &display)
        .args([
            "--unix-socket",
            "--disable-resizing",
            "--output",
            "winit",
            "--socket",
        ])
        .arg(dir.join("control.sock"));
    if view {
        server.arg("--disable-input");
    }
    let mut vnc = server.arg(dir.join("vnc.sock")).spawn()?;
    while !socket(&dir.join("vnc.sock")) {
        live(&mut vnc, "wayvnc")?;
        pause(deadline)?;
    }
    let mut flower = demo
        .then(|| {
            clean(dir, &weston.with_file_name("weston-flower"))
                .env("WAYLAND_DISPLAY", display)
                .env("NIRI_SOCKET", ipc)
                .spawn()
        })
        .transpose()?;
    fs::write(dir.join("ready.tmp"), format!("{} {view}", wm.id()))?;
    fs::rename(dir.join("ready.tmp"), dir.join("ready"))?;
    loop {
        live(&mut output, "Weston")?;
        live(&mut wm, "niri")?;
        live(&mut vnc, "wayvnc")?;
        if let Some(client) = &mut flower {
            if client.try_wait()?.is_some() {
                flower = None;
            }
        }
        thread::sleep(Duration::from_millis(500));
    }
}

fn session(dir: &Path, uid: u32) -> io::Result<(String, PathBuf, bool)> {
    private(dir, uid)?;
    let entry = fs::read_to_string(dir.join("ready"))?;
    let (pid, view) = entry
        .split_once(' ')
        .ok_or_else(|| io::Error::other("invalid desktop state"))?;
    let pid = pid.parse::<u32>().map_err(io::Error::other)?;
    let (display, ipc) =
        endpoints(dir, pid)?.ok_or_else(|| io::Error::other("desktop is offline"))?;
    let endpoint = dir.join("vnc.sock").symlink_metadata()?;
    if !endpoint.file_type().is_socket() || endpoint.uid() != uid || endpoint.mode() & 0o077 != 0 {
        return Err(io::Error::other("viewer socket is not private"));
    }
    Ok((
        display,
        ipc,
        view.parse::<bool>().map_err(io::Error::other)?,
    ))
}

fn relay(path: &Path) -> io::Result<()> {
    if io::stdin().is_terminal() || io::stdout().is_terminal() {
        return Err(io::Error::other(
            "connect requires a binary stdio transport",
        ));
    }
    let mut server = UnixStream::connect(path)?;
    let mut tx = server.try_clone()?;
    thread::spawn(move || {
        let _ = io::copy(&mut io::stdin().lock(), &mut tx);
        let _ = tx.shutdown(Shutdown::Both);
    });
    let mut out = io::stdout().lock();
    let mut buf = [0; 32 * 1024];
    loop {
        let n = server.read(&mut buf)?;
        if n == 0 {
            break;
        }
        out.write_all(&buf[..n])?;
        out.flush()?;
    }
    Ok(())
}

fn execute() -> io::Result<()> {
    let mut args = env::args_os().skip(1);
    let op = args.next().unwrap_or_default();
    if matches!(op.to_str(), Some("-h" | "--help" | "help")) {
        println!("{USAGE}");
        return Ok(());
    }
    let name = args
        .next()
        .and_then(|s| s.into_string().ok())
        .filter(|s| valid(s))
        .ok_or_else(|| io::Error::other(USAGE))?;
    let uid = fs::metadata("/proc/self")?.uid();
    if uid == 0 {
        return Err(io::Error::other("use a non-root Linux user session"));
    }
    let runtime = PathBuf::from(format!("/run/user/{uid}"));
    private(&runtime, uid)?;
    let root = runtime.join("agent-desktop");
    let dir = root.join(&name);
    let unit = format!("workstation-agent-desktop-{name}.service");
    let args: Vec<OsString> = args.collect();
    let action = op.to_str().unwrap_or("");
    if matches!(action, "start" | "__serve") {
        if args.iter().any(|s| s != "--view-only" && s != "--demo") {
            return Err(io::Error::other(USAGE));
        }
        if !root.exists() {
            fs::DirBuilder::new().mode(0o700).create(&root)?;
        }
        private(&root, uid)?;
        if action == "__serve" {
            private(&dir, uid)?;
            return serve(
                &dir,
                args.iter().any(|s| s == "--view-only"),
                args.iter().any(|s| s == "--demo"),
            );
        }
        if dir.try_exists()? {
            return Err(io::Error::new(
                io::ErrorKind::AlreadyExists,
                "desktop name already in use",
            ));
        }
        let s = Command::new(concat!(env!("SYSTEMD"), "/systemd-run"))
            .args([
                "--user",
                "--quiet",
                "--collect",
                "--service-type=exec",
                "--unit",
                &unit,
                "--property=RuntimeDirectoryMode=0700",
                "--property=UMask=0077",
                "--property=KillMode=control-group",
                "--property=TimeoutStopSec=8s",
                "--property=NoNewPrivileges=yes",
                "--property=RestrictAddressFamilies=AF_UNIX",
            ])
            .arg(format!("--property=RuntimeDirectory=agent-desktop/{name}"))
            .arg("--")
            .arg(env::current_exe()?)
            .args(["__serve", &name])
            .args(&args)
            .status()?;
        if !s.success() {
            return Err(io::Error::other(
                "could not start transient desktop service",
            ));
        }
        let deadline = Instant::now() + Duration::from_secs(20);
        while !dir.join("ready").is_file() {
            if !dir.exists() {
                return Err(io::Error::other(format!(
                    "desktop exited; inspect journalctl --user -u {unit}"
                )));
            }
            pause(deadline)?;
        }
    } else if action != "run" && !args.is_empty() {
        return Err(io::Error::other(USAGE));
    }
    if !dir.exists() && action == "status" {
        println!(r#"{{"name":"{name}","running":false}}"#);
        return Ok(());
    }
    private(&root, uid)?;
    if action == "stop" {
        private(&dir, uid)?;
        let s = Command::new(concat!(env!("SYSTEMD"), "/systemctl"))
            .args(["--user", "stop", &unit])
            .status()?;
        return if s.success() {
            Ok(())
        } else {
            Err(io::Error::other("desktop stop failed"))
        };
    }
    let (display, ipc, view) = session(&dir, uid)?;
    let socket = dir.join("vnc.sock");
    match action {
        "start" | "status" => println!(
            r#"{{"name":"{name}","running":true,"width":1280,"height":720,"viewOnly":{view}}}"#
        ),
        "socket" => println!("{}", socket.display()),
        "connect" => relay(&socket)?,
        "run" if args.len() >= 2 && args[0] == "--" => {
            let mut c = clean(&dir, Path::new(&args[1]));
            c.args(&args[2..])
                .env("PATH", env::var_os("PATH").unwrap_or_default())
                .env("WAYLAND_DISPLAY", display)
                .env("NIRI_SOCKET", ipc)
                .env("XDG_SESSION_TYPE", "wayland")
                .env("GDK_BACKEND", "wayland")
                .env("QT_QPA_PLATFORM", "wayland")
                .env("MOZ_ENABLE_WAYLAND", "1");
            return Err(c.exec());
        }
        _ => return Err(io::Error::other(USAGE)),
    }
    Ok(())
}

fn main() {
    if let Err(e) = execute() {
        let _ = writeln!(io::stderr(), "agent-desktop: {e}");
        std::process::exit(1);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn session_names() {
        for n in ["demo", "ci-3", "a", "a12345678901234567890123"] {
            assert!(valid(n));
        }
        for n in [
            "",
            "../test",
            "X",
            "-x",
            "a/b",
            "a:b",
            "a\n",
            "a123456789012345678901234",
        ] {
            assert!(!valid(n));
        }
    }
    #[test]
    fn isolated_config() {
        for s in ["spawn", "include", "screenshot", "environment"] {
            assert!(!CONFIG.contains(s));
        }
        assert!(CONFIG.contains("xwayland-satellite { off; }"));
        let command = clean(Path::new("/example"), Path::new(env!("NIRI")));
        let entries: std::collections::BTreeMap<_, _> = command
            .get_envs()
            .map(|(k, v)| (k.to_string_lossy(), v.unwrap().to_string_lossy()))
            .collect();
        assert_eq!(entries["HOME"], "/example/home");
        assert_eq!(entries["XDG_RUNTIME_DIR"], "/example");
        assert_eq!(
            entries["DBUS_SESSION_BUS_ADDRESS"],
            "unix:path=/example/no-bus"
        );
        for k in [
            "SSH_AUTH_SOCK",
            "DISPLAY",
            "WAYLAND_DISPLAY",
            "WAYLAND_SOCKET",
            "NIRI_SOCKET",
            "XAUTHORITY",
        ] {
            assert!(!entries.contains_key(k));
        }
    }
}
