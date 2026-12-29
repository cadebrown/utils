use clap::{Args, ValueEnum};
use rustix::fs::{FlockOperation, Mode, OFlags, flock, mkdirat, openat};
use serde::{Deserialize, Serialize};
use std::{
    collections::BTreeMap,
    fs::File,
    io::{self, Read, Seek, SeekFrom, Write},
    path::PathBuf,
    process::Command,
    time::{SystemTime, UNIX_EPOCH},
};

const INPUT_LIMIT: u64 = 1024 * 1024;
const STORE_LIMIT: u64 = 16 * 1024;
const RETAIN_DAYS: u64 = 90;

#[derive(Clone, Copy, ValueEnum)]
pub enum Client {
    Codex,
    Claude,
}
#[derive(Args)]
pub struct Options {
    client: Client,
    #[arg(long)]
    record: bool,
    #[arg(long)]
    notify: bool,
}
#[derive(Args)]
pub struct UsageOptions {
    #[arg(long)]
    json: bool,
}

#[derive(Default, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Counts {
    codex: u64,
    claude: u64,
}
#[derive(Default, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Store {
    days: BTreeMap<u64, Counts>,
}
fn invalid(message: &'static str) -> io::Error {
    io::Error::new(io::ErrorKind::InvalidData, message)
}
fn home() -> io::Result<PathBuf> {
    std::env::var_os("HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .ok_or_else(|| invalid("HOME must be an absolute path"))
}
fn directory(create: bool) -> io::Result<File> {
    let mut dir = File::from(rustix::fs::open(
        home()?,
        OFlags::RDONLY | OFlags::DIRECTORY | OFlags::NOFOLLOW | OFlags::CLOEXEC,
        Mode::empty(),
    )?);
    let flags = OFlags::RDONLY | OFlags::DIRECTORY | OFlags::NOFOLLOW | OFlags::CLOEXEC;
    for part in [".local", "state", "setup"] {
        let fd = match openat(&dir, part, flags, Mode::empty()) {
            Err(rustix::io::Errno::NOENT) if create => {
                match mkdirat(&dir, part, Mode::RWXU) {
                    Ok(()) | Err(rustix::io::Errno::EXIST) => (),
                    Err(e) => return Err(e.into()),
                }
                openat(&dir, part, flags, Mode::empty()).map_err(|e| {
                    io::Error::other(format!("open newly created state directory: {e}"))
                })?
            }
            other => other?,
        };
        dir = fd.into();
    }
    Ok(dir)
}
fn open_store(create: bool) -> io::Result<Option<File>> {
    let dir = match directory(create) {
        Ok(d) => d,
        Err(e) if !create && e.kind() == io::ErrorKind::NotFound => return Ok(None),
        Err(e) => return Err(e),
    };
    let flags = OFlags::NOFOLLOW | OFlags::CLOEXEC | OFlags::NONBLOCK;
    let opened = if create {
        match openat(
            &dir,
            "agent-events.json",
            flags | OFlags::RDWR | OFlags::CREATE | OFlags::EXCL,
            Mode::RUSR | Mode::WUSR,
        ) {
            Err(rustix::io::Errno::EXIST) => openat(
                &dir,
                "agent-events.json",
                flags | OFlags::RDWR,
                Mode::empty(),
            ),
            result => result,
        }
    } else {
        openat(
            &dir,
            "agent-events.json",
            flags | OFlags::RDONLY,
            Mode::empty(),
        )
    };
    let file = match opened {
        Ok(fd) => File::from(fd),
        Err(rustix::io::Errno::NOENT) if !create => return Ok(None),
        Err(e) => return Err(io::Error::other(format!("open aggregate: {e}"))),
    };
    let meta = file.metadata()?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::MetadataExt;
        if meta.nlink() != 1 {
            return Err(invalid("aggregate must not have hard links"));
        }
    }
    if !meta.is_file() {
        return Err(invalid("aggregate must be a regular file"));
    }
    Ok(Some(file))
}
fn read_store(file: &mut File) -> io::Result<Store> {
    let mut data = Vec::new();
    (&mut *file).take(STORE_LIMIT + 1).read_to_end(&mut data)?;
    if data.len() as u64 > STORE_LIMIT {
        return Err(invalid("aggregate exceeds size limit"));
    }
    if data.is_empty() {
        return Ok(Store::default());
    }
    let store: Store = serde_json::from_slice(&data).map_err(|_| invalid("invalid aggregate"))?;
    if store.days.len() > RETAIN_DAYS as usize || store.days.keys().any(|day| *day > 2_932_896) {
        return Err(invalid("aggregate exceeds day limit"));
    }
    Ok(store)
}
fn today() -> io::Result<u64> {
    Ok(SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_err(|_| invalid("clock before epoch"))?
        .as_secs()
        / 86400)
}
fn record(client: Client) -> io::Result<()> {
    let mut file = open_store(true)?.expect("created aggregate");
    flock(&file, FlockOperation::LockExclusive)?;
    let mut store = read_store(&mut file)?;
    let day = today()?;
    store
        .days
        .retain(|d, _| *d <= day && day - *d < RETAIN_DAYS);
    let counts = store.days.entry(day).or_default();
    let count = match client {
        Client::Codex => &mut counts.codex,
        Client::Claude => &mut counts.claude,
    };
    *count = count
        .checked_add(1)
        .ok_or_else(|| invalid("aggregate count overflow"))?;
    let bytes = serde_json::to_vec(&store)?;
    file.seek(SeekFrom::Start(0))?;
    file.write_all(&bytes)?;
    file.set_len(bytes.len() as u64)?;
    file.sync_all()?;
    Ok(())
}
fn notify() -> io::Result<()> {
    #[cfg(target_os = "macos")]
    let mut command = {
        let mut c = Command::new("osascript");
        c.args([
            "-e",
            "display notification \"An agent turn finished.\" with title \"Setup\"",
        ]);
        c
    };
    #[cfg(not(target_os = "macos"))]
    let mut command = {
        let mut c = Command::new("notify-send");
        c.args(["Setup", "An agent turn finished."]);
        c
    };
    let status = command
        .stdin(std::process::Stdio::null())
        .stdout(std::process::Stdio::null())
        .stderr(std::process::Stdio::null())
        .status()?;
    if !status.success() {
        return Err(io::Error::other("desktop notification failed"));
    }
    Ok(())
}
pub fn run(options: Options) -> io::Result<bool> {
    let mut input = Vec::new();
    io::stdin()
        .lock()
        .take(INPUT_LIMIT + 1)
        .read_to_end(&mut input)?;
    if input.len() as u64 > INPUT_LIMIT {
        return Err(invalid("hook input exceeds size limit"));
    }
    let value: serde_json::Value =
        serde_json::from_slice(&input).map_err(|_| invalid("invalid hook input"))?;
    if value.get("hook_event_name").and_then(|v| v.as_str()) != Some("Stop") {
        return Err(invalid("unsupported hook event"));
    }
    if options.record {
        record(options.client)?;
    }
    if options.notify {
        notify()?;
    }
    println!("{{}}");
    Ok(true)
}
// Gregorian civil date corresponding to a UTC epoch day, valid through year 9999.
fn date(day: u64) -> String {
    let z = day as i64 + 719_468;
    let era = z / 146_097;
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1_460 + doe / 36_524 - doe / 146_096) / 365;
    let mut year = yoe + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let month = mp + if mp < 10 { 3 } else { -9 };
    year += i64::from(month <= 2);
    format!("{year:04}-{month:02}-{d:02}")
}
pub fn usage(options: UsageOptions) -> io::Result<bool> {
    let store = match open_store(false)? {
        Some(mut file) => {
            flock(&file, FlockOperation::LockShared)?;
            read_store(&mut file)?
        }
        None => Store::default(),
    };
    if options.json {
        serde_json::to_writer_pretty(io::stdout().lock(), &store)?;
        println!();
    } else {
        println!("UTC date    codex  claude");
        for (day, counts) in store.days {
            println!("{}  {}  {}", date(day), counts.codex, counts.claude);
        }
    }
    Ok(true)
}
