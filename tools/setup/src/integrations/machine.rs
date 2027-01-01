//! Explicit, create-only machine enrollment. Ordinary inventory reads local
//! metadata only. Never render or derive Debug for the bearer credential.
use rustix::fs::{AtFlags, FileType, Mode, OFlags, fstat, mkdirat, open, openat, unlinkat};
use serde::{Deserialize, Serialize};
use std::{
    fs::File,
    io::{self, Read, Write},
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
    time::{SystemTime, UNIX_EPOCH},
};
use zeroize::Zeroizing;

const FILE: &str = "enrollment.json";
const LIMIT: usize = 16 * 1024;
const RECORD_LIMIT: u64 = 64 * 1024;
const EXISTS: &str = "Machine already enrolled. Review the existing enrollment before rotating it.";
const INVALID: &str =
    "Invalid service account token. Pipe the raw result of op service-account create.";
const UNTRUSTED: &str =
    "Unsafe machine enrollment location. Check ownership, links and permissions.";
const DAMAGED: &str = "Invalid or incomplete machine enrollment. Review the local record.";

pub(super) struct MachineToken(Zeroizing<String>);

impl MachineToken {
    pub(super) fn expose(&self) -> &str {
        self.0.as_str()
    }

    fn parse(bytes: &[u8]) -> io::Result<Self> {
        let bytes = bytes
            .strip_suffix(b"\r\n")
            .or_else(|| bytes.strip_suffix(b"\n"))
            .unwrap_or(bytes);
        if !(32..=LIMIT).contains(&bytes.len())
            || !bytes.starts_with(b"ops_")
            || !bytes[4..]
                .iter()
                .all(|b| b.is_ascii_alphanumeric() || b"_-+/=".contains(b))
        {
            return Err(io::Error::other(INVALID));
        }
        let text = std::str::from_utf8(bytes).map_err(|_| io::Error::other(INVALID))?;
        Ok(Self(Zeroizing::new(text.to_owned())))
    }
}

#[derive(Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Record {
    version: u8,
    backend: String,
    // A local reminder only. The provider enforces the actual expiry.
    expires_at: Option<u64>,
    // Empty on macOS. Linux stores only the systemd encrypted envelope.
    #[serde(skip_serializing_if = "Option::is_none")]
    ciphertext: Option<String>,
}

fn now() -> io::Result<u64> {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .map_err(|_| io::Error::other("Check system clock"))
}

fn home() -> io::Result<PathBuf> {
    let uid = rustix::process::getuid();
    if uid.is_root() || uid != rustix::process::geteuid() {
        return Err(io::Error::other("Use the ordinary account without sudo"));
    }
    std::env::var_os("HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .ok_or_else(|| io::Error::other("Expected an absolute home directory"))
}

// Do not follow a replaced parent or write through a symlink. Private storage
// lives outside the configuration tree and never uses a checkout-relative path.
fn directory(home: &Path, create: bool) -> io::Result<File> {
    if !home.is_absolute() || home.canonicalize()? != home {
        return Err(io::Error::other(UNTRUSTED));
    }
    let flags = OFlags::RDONLY | OFlags::DIRECTORY | OFlags::CLOEXEC | OFlags::NOFOLLOW;
    let mut dir = File::from(open(home, flags, Mode::empty())?);
    let uid = rustix::process::getuid().as_raw();
    for component in [".local", "state", "setup", "machine"] {
        let meta = dir.metadata()?;
        if meta.uid() != uid || meta.mode() & 0o022 != 0 {
            return Err(io::Error::other(UNTRUSTED));
        }
        let child = match openat(&dir, component, flags, Mode::empty()) {
            Err(rustix::io::Errno::NOENT) if create => {
                mkdirat(&dir, component, Mode::RWXU)?;
                openat(&dir, component, flags, Mode::empty())?
            }
            other => other?,
        };
        dir = child.into();
    }
    let meta = dir.metadata()?;
    if meta.uid() != uid || meta.mode() & 0o777 != 0o700 {
        return Err(io::Error::other(UNTRUSTED));
    }
    Ok(dir)
}

fn read_record(dir: &File) -> io::Result<Option<Record>> {
    let flags = OFlags::RDONLY | OFlags::NOFOLLOW | OFlags::CLOEXEC | OFlags::NONBLOCK;
    let file = match openat(dir, FILE, flags, Mode::empty()) {
        Err(rustix::io::Errno::NOENT) => return Ok(None),
        other => File::from(other?),
    };
    let m = file.metadata()?;
    if !m.is_file()
        || m.nlink() != 1
        || m.uid() != rustix::process::getuid().as_raw()
        || m.mode() & 0o777 != 0o600
        || m.len() > RECORD_LIMIT
    {
        return Err(io::Error::other(UNTRUSTED));
    }
    let mut bytes = Vec::new();
    file.take(RECORD_LIMIT + 1).read_to_end(&mut bytes)?;
    let r: Record = serde_json::from_slice(&bytes).map_err(|_| io::Error::other(DAMAGED))?;
    if r.version != 1
        || r.backend != storage::NAME
        || bytes.len() as u64 > RECORD_LIMIT
        || !storage::valid(&r)
    {
        return Err(io::Error::other(DAMAGED));
    }
    Ok(Some(r))
}

fn metadata() -> io::Result<Option<Record>> {
    let dir = match directory(&home()?, false) {
        Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(None),
        other => other?,
    };
    // A provider prompt or a pending Keychain write must never freeze
    // offline inventory. A subsequent check can retry once the writer exits.
    dir.try_lock_shared()
        .map_err(|_| io::Error::other("Machine enrollment busy or unavailable. Retry later."))?;
    read_record(&dir)
}

pub(super) fn enrolled() -> io::Result<bool> {
    Ok(metadata()?.is_some())
}

pub(super) fn expires_at() -> io::Result<Option<u64>> {
    Ok(metadata()?.and_then(|r| r.expires_at))
}

pub(super) fn load() -> io::Result<Option<MachineToken>> {
    let Some(record) = metadata()? else {
        return Ok(None);
    };
    let timestamp = now()?;
    if record.expires_at.is_some_and(|t| t <= timestamp) {
        return Err(io::Error::other(
            "Machine enrollment expired. Review and rotate the service account.",
        ));
    }
    storage::load(&record).map(Some)
}

fn reserve(dir: &File) -> io::Result<File> {
    let flags = OFlags::CREATE | OFlags::EXCL | OFlags::WRONLY | OFlags::CLOEXEC | OFlags::NOFOLLOW;
    match openat(dir, FILE, flags, Mode::RUSR | Mode::WUSR) {
        Err(rustix::io::Errno::EXIST) => Err(io::Error::other(EXISTS)),
        other => Ok(File::from(other?)),
    }
}

fn fresh(home: &Path) -> io::Result<File> {
    let dir = directory(home, true)?;
    dir.lock()?;
    if read_record(&dir)?.is_some() {
        return Err(io::Error::other(EXISTS));
    }
    Ok(dir)
}

pub(super) fn preflight() -> io::Result<()> {
    let dir = fresh(&home()?)?;
    // Exercise an exclusive create and a round trip with a harmless fixture.
    let probe = reserve(&dir)?;
    unlinkat(&dir, FILE, AtFlags::empty())?;
    drop(probe);
    storage::preflight()
}

fn save(
    dir: &File,
    record: &Record,
    write_secret: impl FnOnce() -> io::Result<()>,
) -> io::Result<()> {
    let mut file = reserve(dir)?;
    let result = (|| {
        serde_json::to_writer(&file, record)
            .map_err(|_| io::Error::other("Cannot write enrollment record"))?;
        file.flush()?;
        file.sync_all()?;
        write_secret()
    })();
    if result.is_err() {
        // Exclusive lock and unique inode protect an earlier enrollment.
        let m = fstat(&file)?;
        let current = rustix::fs::statat(dir, FILE, AtFlags::SYMLINK_NOFOLLOW)?;
        if current.st_ino == m.st_ino && current.st_dev == m.st_dev {
            unlinkat(dir, FILE, AtFlags::empty())?;
        }
    }
    result
}

pub(super) fn enroll(expiry_days: u32) -> io::Result<()> {
    let input = io::stdin();
    if FileType::from_raw_mode(fstat(&input)?.st_mode) != FileType::Fifo {
        return Err(io::Error::other(
            "Enrollment requires a direct pipe on stdin. Do not type or save a token.",
        ));
    }
    let mut buf = Zeroizing::new(vec![0u8; LIMIT + 3]);
    let mut n = 0;
    while n < buf.len() {
        let got = rustix::io::read(&input, &mut buf[n..])?;
        if got == 0 {
            break;
        }
        n += got;
    }
    let token = MachineToken::parse(&buf[..n])?;
    let dir = fresh(&home()?)?;
    let expires_at = if expiry_days == 0 {
        None
    } else {
        Some(now()? + u64::from(expiry_days) * 86400)
    };
    let record = Record {
        version: 1,
        backend: storage::NAME.into(),
        expires_at,
        ciphertext: storage::seal(&token)?,
    };
    save(&dir, &record, || storage::store(&token))
}

#[cfg(target_os = "macos")]
mod storage {
    use super::*;
    use security_framework::os::macos::keychain::SecKeychain;

    pub(super) const NAME: &str = "macos-keychain";
    const SERVICE: &str = "workstation.setup.1password";
    const ACCOUNT: &str = "machine";
    fn denied(_: security_framework::base::Error) -> io::Error {
        io::Error::other(
            "Cannot access the macOS Keychain. Unlock the login keychain and approve this executable.",
        )
    }
    pub(super) fn valid(r: &Record) -> bool {
        r.ciphertext.is_none()
    }
    pub(super) fn seal(_: &MachineToken) -> io::Result<Option<String>> {
        Ok(None)
    }
    pub(super) fn store(token: &MachineToken) -> io::Result<()> {
        let keychain = SecKeychain::default().map_err(denied)?;
        keychain
            .add_generic_password(SERVICE, ACCOUNT, token.expose().as_bytes())
            .map_err(|e| {
                if e.code() == -25299 {
                    io::Error::other(EXISTS)
                } else {
                    denied(e)
                }
            })
    }
    pub(super) fn load(_: &Record) -> io::Result<MachineToken> {
        let keychain = SecKeychain::default().map_err(denied)?;
        let (bytes, _) = keychain
            .find_generic_password(SERVICE, ACCOUNT)
            .map_err(denied)?;
        MachineToken::parse(bytes.as_ref())
    }
    pub(super) fn preflight() -> io::Result<()> {
        let keychain = SecKeychain::default().map_err(denied)?;
        match keychain.find_generic_password(SERVICE, ACCOUNT) {
            Ok(_) => return Err(io::Error::other(EXISTS)),
            Err(e) if e.code() == -25300 => (),
            Err(e) => return Err(denied(e)),
        }
        let account = format!("probe-{}-{}", std::process::id(), now()?);
        let sample = b"disposable workstation storage test";
        keychain
            .add_generic_password(SERVICE, &account, sample)
            .map_err(denied)?;
        let (value, item) = keychain
            .find_generic_password(SERVICE, &account)
            .map_err(denied)?;
        let ok = value.as_ref() == sample;
        item.delete();
        if !ok {
            return Err(io::Error::other("Keychain round trip failed"));
        }
        Ok(())
    }
}

#[cfg(target_os = "linux")]
mod storage {
    use super::*;
    use std::process::{Command, Stdio};
    pub(super) const NAME: &str = "linux-systemd-host-tpm2";
    pub(super) fn valid(r: &Record) -> bool {
        r.ciphertext.as_ref().is_some_and(|c| {
            !c.is_empty()
                && c.bytes()
                    .all(|b| b.is_ascii_alphanumeric() || b" +/=\r\n".contains(&b))
        })
    }
    fn crypt(encrypt: bool, input: &[u8]) -> io::Result<Zeroizing<Vec<u8>>> {
        let mut child = Command::new("/run/current-system/sw/bin/systemd-creds")
            .env_clear()
            .current_dir("/")
            .args(["--user", "--no-ask-password", "--name=setup-op-machine"])
            .args(if encrypt {
                ["--with-key=host+tpm2", "encrypt"]
            } else {
                ["--refuse-null", "decrypt"]
            })
            .args(["-", "-"])
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .spawn()
            .map_err(|_| io::Error::other("systemd-creds unavailable on this host"))?;
        let written = child.stdin.take().unwrap().write_all(input);
        let out = child.wait_with_output()?;
        let output = Zeroizing::new(out.stdout);
        if written.is_err()
            || !out.status.success()
            || output.is_empty()
            || output.len() > RECORD_LIMIT as usize / 2
        {
            return Err(io::Error::other(
                "systemd-creds failed. Verify user credential support, TPM and host key.",
            ));
        }
        Ok(output)
    }
    pub(super) fn seal(token: &MachineToken) -> io::Result<Option<String>> {
        let encrypted = crypt(true, token.expose().as_bytes())?;
        String::from_utf8(encrypted.to_vec())
            .map(Some)
            .map_err(|_| io::Error::other("Invalid encrypted credential"))
    }
    pub(super) fn store(_: &MachineToken) -> io::Result<()> {
        Ok(())
    }
    pub(super) fn load(r: &Record) -> io::Result<MachineToken> {
        let value = r
            .ciphertext
            .as_ref()
            .ok_or_else(|| io::Error::other(DAMAGED))?;
        let bytes = crypt(false, value.as_bytes())?;
        MachineToken::parse(&bytes)
    }
    pub(super) fn preflight() -> io::Result<()> {
        let sample = b"disposable workstation storage test";
        if crypt(false, &crypt(true, sample)?)?.as_slice() != sample {
            return Err(io::Error::other("systemd credential round trip failed"));
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::{PermissionsExt, symlink};

    fn fixture() -> (tempfile::TempDir, PathBuf) {
        let root = tempfile::tempdir().unwrap();
        let home = root.path().canonicalize().unwrap();
        std::fs::set_permissions(&home, std::fs::Permissions::from_mode(0o700)).unwrap();
        (root, home)
    }

    fn record() -> Record {
        Record {
            version: 1,
            backend: storage::NAME.to_owned(),
            expires_at: Some(1234),
            ciphertext: if cfg!(target_os = "linux") {
                Some("dGVzdA==\n".to_owned())
            } else {
                None
            },
        }
    }

    #[test]
    fn raw_input_is_bounded_and_never_echoed() {
        let value = format!("ops_{}", "a".repeat(61));
        for suffix in ["", "\n", "\r\n"] {
            let token = MachineToken::parse(format!("{value}{suffix}").as_bytes()).unwrap();
            assert!(token.expose() == value);
        }
        for bad in [
            "".to_owned(),
            "ordinary text".to_owned(),
            format!("  {value}"),
            format!("{value}\n{value}"),
            format!("{value}\0"),
            format!("ops_{}", "b".repeat(LIMIT)),
        ] {
            let e = MachineToken::parse(bad.as_bytes()).err().unwrap();
            assert_eq!(e.to_string(), INVALID);
        }
    }

    #[test]
    fn metadata_without_real_backends_and_duplicate_refusal() {
        let (_tmp, home) = fixture();
        assert!(directory(&home, false).is_err());
        let dir = fresh(&home).unwrap();
        assert!(read_record(&dir).unwrap().is_none());
        save(&dir, &record(), || Ok(())).unwrap();
        assert_eq!(read_record(&dir).unwrap().unwrap().expires_at, Some(1234));
        assert!(
            save(&dir, &record(), || panic!(
                "must reject a duplicate before storing"
            ))
            .is_err()
        );
        drop(dir);
        assert_eq!(fresh(&home).err().unwrap().to_string(), EXISTS);
    }

    #[test]
    fn failed_storage_releases_metadata_reservation() {
        let (_tmp, home) = fixture();
        let dir = fresh(&home).unwrap();
        assert!(save(&dir, &record(), || Err(io::Error::other("fixture failed"))).is_err());
        assert!(read_record(&dir).unwrap().is_none());
        save(&dir, &record(), || Ok(())).unwrap();
        assert!(read_record(&dir).unwrap().is_some());
    }

    #[test]
    fn linked_or_public_storage_and_damaged_metadata_rejected() {
        let (_tmp, home) = fixture();
        let dir = fresh(&home).unwrap();
        let root = home.join(".local/state/setup/machine");
        let file = root.join(FILE);
        let other = home.join("other");
        std::fs::write(&other, "unchanged").unwrap();
        symlink(&other, &file).unwrap();
        assert!(read_record(&dir).is_err());
        assert!(reserve(&dir).is_err());
        assert_eq!(std::fs::read_to_string(&other).unwrap(), "unchanged");
        std::fs::remove_file(&file).unwrap();
        std::fs::hard_link(&other, &file).unwrap();
        assert!(read_record(&dir).is_err());
        std::fs::remove_file(&file).unwrap();
        reserve(&dir).unwrap().write_all(b"not a record").unwrap();
        assert!(read_record(&dir).is_err());
        std::fs::set_permissions(&file, std::fs::Permissions::from_mode(0o644)).unwrap();
        assert_eq!(read_record(&dir).err().unwrap().to_string(), UNTRUSTED);
        std::fs::set_permissions(&root, std::fs::Permissions::from_mode(0o755)).unwrap();
        assert!(directory(&home, false).is_err());
    }

    #[test]
    fn path_checks_do_not_follow_parent_links() {
        let (_tmp, home) = fixture();
        let target = home.join("redirect");
        std::fs::create_dir(&target).unwrap();
        symlink(&target, home.join(".local")).unwrap();
        assert!(fresh(&home).is_err());
        assert_eq!(std::fs::read_dir(&target).unwrap().count(), 0);
    }
}
