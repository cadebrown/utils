use serde::{Deserialize, Serialize};
use std::{
    collections::BTreeMap,
    env, fs,
    io::{self, Read},
    path::{Path, PathBuf},
    time::SystemTime,
};
use sysinfo::System;

mod checkout;

pub const VERSION: &str = env!("CARGO_PKG_VERSION");
pub const SCHEMA: u8 = 1;

#[derive(Debug, Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Inventory {
    pub host: String,
    pub revision: String,
    pub source_timestamp: Option<u64>,
    pub tools: Vec<String>,
    pub capabilities: Vec<String>,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub versions: BTreeMap<String, String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub external: Vec<String>,
}

fn config_path() -> Option<PathBuf> {
    let absolute = |name| {
        env::var_os(name)
            .map(PathBuf::from)
            .filter(|p| p.is_absolute())
    };
    absolute("XDG_CONFIG_HOME")
        .or_else(|| absolute("HOME").map(|p| p.join(".config")))
        .map(|p| p.join("setup/inventory.json"))
}

pub fn inventory() -> Result<Option<Inventory>, String> {
    let path = config_path().ok_or("Set HOME or XDG_CONFIG_HOME to locate the inventory")?;
    inspect(&path)
}

fn inspect(path: &Path) -> Result<Option<Inventory>, String> {
    const LIMIT: u64 = 1 << 20;
    // Check the target first so a FIFO cannot stall login. Managed files may be symlinks.
    match path.metadata() {
        Err(e) if e.kind() == io::ErrorKind::NotFound && !path.is_symlink() => return Ok(None),
        Err(e) => return Err(format!("Cannot inspect inventory ({})", e.kind())),
        Ok(info) if !info.is_file() => return Err("Inventory must be a regular file".into()),
        Ok(_) => {}
    }
    let mut bytes = Vec::new();
    fs::File::open(path)
        .and_then(|f| f.take(LIMIT + 1).read_to_end(&mut bytes))
        .map_err(|e| format!("Cannot read inventory ({})", e.kind()))?;
    if bytes.len() as u64 > LIMIT {
        return Err("Inventory exceeds 1 MiB".into());
    }
    let data: Inventory = serde_json::from_slice(&bytes).map_err(|e| {
        format!(
            "Invalid inventory at line {}, column {}",
            e.line(),
            e.column()
        )
    })?;
    if data
        .tools
        .iter()
        .chain(&data.capabilities)
        .chain(&data.external)
        .chain(data.versions.keys())
        .chain([&data.host, &data.revision])
        .any(|s| s.trim().is_empty() || s.chars().any(char::is_control))
    {
        return Err("Inventory names must be nonempty and contain no control characters".into());
    }
    if data
        .versions
        .values()
        .any(|s| s.chars().any(char::is_control))
    {
        return Err("Inventory versions contain control characters".into());
    }
    Ok(Some(data))
}

fn generation_number(target: &Path) -> Option<u64> {
    target
        .file_name()?
        .to_str()?
        .strip_prefix("system-")?
        .strip_suffix("-link")?
        .parse()
        .ok()
}

fn profile(system: &Path, running: &Path) -> (Option<u64>, Option<bool>) {
    let generation = fs::read_link(system)
        .ok()
        .and_then(|p| generation_number(&p));
    let matches = system
        .canonicalize()
        .ok()
        .zip(running.canonicalize().ok())
        .map(|(a, b)| a == b);
    (generation, matches)
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Space {
    pub used_bytes: u64,
    pub total_bytes: u64,
}

fn disk() -> Option<Space> {
    // Probe only the root filesystem. Enumerating other mounts can contact network filesystems.
    let stat = rustix::fs::statvfs("/").ok()?;
    let total = stat.f_blocks.checked_mul(stat.f_frsize)?;
    let available = stat.f_bavail.checked_mul(stat.f_frsize)?;
    (total > 0).then_some(Space {
        total_bytes: total,
        used_bytes: total.saturating_sub(available),
    })
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Status {
    pub schema_version: u8,
    pub version: &'static str,
    pub hostname: Option<String>,
    pub os: Option<String>,
    pub architecture: &'static str,
    pub cpu: Option<String>,
    pub logical_cpus: usize,
    pub uptime_seconds: u64,
    pub load: [f64; 3],
    pub memory: Space,
    pub disk: Option<Space>,
    pub generation: Option<u64>,
    pub running_matches_profile: Option<bool>,
    pub source_age_seconds: Option<u64>,
    pub inventory: Option<Inventory>,
    pub inventory_error: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub checkout: Option<checkout::Checkout>,
}

fn printable(s: &str) -> Option<String> {
    let text: String = s.chars().filter(|c| !c.is_control()).collect();
    (!text.trim().is_empty()).then(|| text.trim().to_owned())
}

impl Status {
    pub fn collect(sys: &mut System) -> Self {
        sys.refresh_memory();
        sys.refresh_cpu_all();
        let load = System::load_average();
        let (generation, running_matches_profile) = profile(
            Path::new("/nix/var/nix/profiles/system"),
            Path::new("/run/current-system"),
        );
        let (inventory, inventory_error) = match inventory() {
            Ok(inv) => (inv, None),
            Err(e) => (None, Some(e)),
        };
        let source_age_seconds = inventory
            .as_ref()
            .and_then(|inv| inv.source_timestamp)
            .and_then(|t| {
                SystemTime::now()
                    .duration_since(SystemTime::UNIX_EPOCH)
                    .ok()?
                    .as_secs()
                    .checked_sub(t)
            });
        Self {
            schema_version: SCHEMA,
            version: VERSION,
            hostname: System::host_name().as_deref().and_then(printable),
            os: System::long_os_version().as_deref().and_then(printable),
            architecture: env::consts::ARCH,
            cpu: sys.cpus().first().and_then(|cpu| printable(cpu.brand())),
            logical_cpus: sys.cpus().len(),
            uptime_seconds: System::uptime(),
            load: [load.one, load.five, load.fifteen],
            memory: Space {
                used_bytes: sys.used_memory(),
                total_bytes: sys.total_memory(),
            },
            disk: disk(),
            generation,
            running_matches_profile,
            source_age_seconds,
            inventory,
            inventory_error,
            checkout: None,
        }
    }

    pub fn compare_checkout(&mut self, root: &Path) -> io::Result<()> {
        let revision = self.inventory.as_ref().map(|inv| inv.revision.as_str());
        self.checkout = Some(checkout::inspect(root, revision)?);
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn generation_is_a_profile_link_number() {
        assert_eq!(
            generation_number(Path::new("../profiles/system-42-link")),
            Some(42)
        );
        for invalid in [
            "system-9",
            "system-x-link",
            "/nix/store/abc-system-42-link",
            "home-42-link",
        ] {
            assert_eq!(generation_number(Path::new(invalid)), None);
        }
    }

    #[test]
    fn profile_generation_is_independent_of_running_identity() {
        use std::os::unix::fs::symlink;
        let tmp = tempfile::tempdir().unwrap();
        let dir = tmp.path();
        let selected = dir.join("system");
        let running = dir.join("current-system");
        fs::create_dir(dir.join("system-8-link")).unwrap();
        fs::create_dir(dir.join("system-9-link")).unwrap();
        symlink("system-9-link", &selected).unwrap();
        assert_eq!(profile(&selected, &running), (Some(9), None));
        symlink("system-8-link", &running).unwrap();
        assert_eq!(profile(&selected, &running), (Some(9), Some(false)));
        fs::remove_file(&selected).unwrap();
        symlink("system-8-link", &selected).unwrap();
        assert_eq!(profile(&selected, &running), (Some(8), Some(true)));
    }
}
