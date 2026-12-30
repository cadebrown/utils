//! Explicit, repository-scoped GitHub App operations.
use clap::{Args, Subcommand};
use jsonwebtoken::{Algorithm, EncodingKey, Header, encode};
use reqwest::{Method, blocking::Client, redirect::Policy};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    fs,
    io::{self, Read},
    path::PathBuf,
    process::Command,
    time::{SystemTime, UNIX_EPOCH},
};

#[derive(Args)]
pub struct Github {
    /// Explicit private configuration file
    #[arg(long)]
    config: Option<PathBuf>,
    /// Repository name under the configured owner (only for unpinned configs)
    #[arg(long)]
    repo: Option<String>,
    #[command(subcommand)]
    command: Action,
}
#[derive(Subcommand)]
enum Action {
    /// Verify the app installation and selected repository
    Verify,
    /// Create a pull request in the selected repository
    Open {
        #[arg(long)]
        head: String,
        #[arg(long)]
        base: String,
        #[arg(long)]
        title: String,
        #[arg(long)]
        body_file: PathBuf,
        #[arg(long)]
        draft: bool,
    },
    /// Read reviews, inline comments, general comments and thread status
    Read {
        #[arg(long)]
        pr: u64,
    },
    /// Reply to a top-level inline review comment; body is read from stdin
    ReplyInline {
        #[arg(long)]
        pr: u64,
        #[arg(long)]
        comment: u64,
    },
    /// Add a general pull request comment; body is read from stdin
    Comment {
        #[arg(long)]
        pr: u64,
    },
}
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Config {
    app_id: u64,
    installation_id: u64,
    owner: String,
    repository: Option<String>,
    repository_id: Option<u64>,
    key: Key,
}
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Key {
    path: Option<PathBuf>,
    op_reference: Option<String>,
}
#[derive(Serialize)]
struct Claims {
    iat: u64,
    exp: u64,
    iss: String,
}

fn valid_name(s: &str) -> bool {
    !s.is_empty()
        && s.len() <= 100
        && s.bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_' || b == b'.')
        && s != "."
        && s != ".."
}
fn config(path: &PathBuf) -> Result<Config, String> {
    if !path
        .metadata()
        .is_ok_and(|m| m.is_file() && m.len() <= 65536)
    {
        return Err("Expected a regular GitHub configuration up to 64 KiB".into());
    }
    let text =
        fs::read_to_string(path).map_err(|_| "Cannot read GitHub configuration".to_string())?;
    let c: Config =
        serde_json::from_str(&text).map_err(|_| "Invalid GitHub configuration".to_string())?;
    if c.app_id == 0
        || c.installation_id == 0
        || !valid_name(&c.owner)
        || c.repository.is_some() != c.repository_id.is_some()
        || c.repository_id == Some(0)
        || c.repository.as_ref().is_some_and(|name| !valid_name(name))
        || c.key.path.is_some() == c.key.op_reference.is_some()
    {
        return Err(
            "Invalid GitHub configuration: check IDs, names, and exactly one key source".into(),
        );
    }
    Ok(c)
}
fn key(k: &Key) -> Result<Vec<u8>, String> {
    if let Some(path) = &k.path {
        #[cfg(unix)]
        {
            use std::os::unix::fs::MetadataExt;
            let fd = rustix::fs::open(
                path,
                rustix::fs::OFlags::RDONLY
                    | rustix::fs::OFlags::NOFOLLOW
                    | rustix::fs::OFlags::CLOEXEC
                    | rustix::fs::OFlags::NONBLOCK,
                rustix::fs::Mode::empty(),
            )
            .map_err(|_| "Cannot open signing key".to_string())?;
            let file = fs::File::from(fd);
            let m = file
                .metadata()
                .map_err(|_| "Cannot inspect signing key".to_string())?;
            if !m.is_file()
                || m.mode() & 0o077 != 0
                || m.uid() != rustix::process::geteuid().as_raw()
            {
                return Err("Signing key must be a regular file owned by the current user and inaccessible to group and others".into());
            }
            let mut bytes = Vec::new();
            file.take(65537)
                .read_to_end(&mut bytes)
                .map_err(|_| "Cannot read signing key".to_string())?;
            if bytes.len() > 65536 {
                return Err("Signing key is too large".into());
            }
            Ok(bytes)
        }
        #[cfg(not(unix))]
        {
            return Err(
                "Protected key paths are supported only on Unix; use an op reference".into(),
            );
        }
    } else {
        let reference = k.op_reference.as_ref().ok_or("Missing key source")?;
        if !reference.starts_with("op://") || reference.contains('\n') {
            return Err("Invalid op reference".into());
        }
        let output = Command::new("op")
            .args(["read", reference])
            .output()
            .map_err(|_| "Cannot run op; install and sign in to the 1Password CLI".to_string())?;
        if !output.status.success() {
            return Err("1Password could not read the signing key".into());
        }
        Ok(output.stdout)
    }
}
trait Transport {
    fn request(
        &self,
        method: Method,
        path: &str,
        token: &str,
        body: Option<Value>,
    ) -> Result<Value, String>;
}
struct Http(Client);
impl Transport for Http {
    fn request(
        &self,
        method: Method,
        path: &str,
        token: &str,
        body: Option<Value>,
    ) -> Result<Value, String> {
        let mut request = self
            .0
            .request(method, format!("https://api.github.com{path}"))
            .bearer_auth(token)
            .header("Accept", "application/vnd.github+json")
            .header("X-GitHub-Api-Version", "2022-11-28");
        if let Some(body) = body {
            request = request.json(&body);
        }
        let response = request
            .send()
            .map_err(|_| "GitHub request failed".to_string())?;
        let status = response.status();
        if !status.is_success() {
            // Only describe PR validation failures. Credential endpoints and
            // arbitrary provider bodies are never echoed to the terminal.
            if status.as_u16() == 422
                && path.ends_with("/pulls")
                && let Ok(data) = response.json::<Value>()
            {
                let reason = match data["errors"][0]["message"].as_str() {
                    Some("not all refs are readable") => {
                        "check the installation's Contents read permission and both branch names"
                    }
                    _ => {
                        "check branch names, existing pull requests and the comparison against the base branch"
                    }
                };
                return Err(format!("GitHub declined the pull request (422), {reason}"));
            }
            return Err(format!("GitHub request failed with HTTP {status}"));
        }
        response
            .json()
            .map_err(|_| "GitHub returned invalid JSON".into())
    }
}
fn select_repository(
    c: &Config,
    requested: Option<String>,
) -> Result<(String, Option<u64>), String> {
    match (&c.repository, c.repository_id, requested) {
        (Some(name), Some(id), None) => Ok((name.clone(), Some(id))),
        (Some(_), Some(_), Some(_)) => Err("--repo cannot override a pinned repository".into()),
        (None, None, Some(name)) if valid_name(&name) => Ok((name, None)),
        (None, None, _) => Err("An unpinned configuration requires a valid --repo name".into()),
        _ => Err("Repository name and ID must both be set or both omitted".into()),
    }
}
#[derive(Clone, Copy, PartialEq)]
enum Grant {
    Read,
    Discuss,
    Open,
}

fn authenticate(
    t: &impl Transport,
    c: &Config,
    name: &str,
    pinned_id: Option<u64>,
    jwt: &str,
    grant: Grant,
) -> Result<(String, u64), String> {
    let installation = t.request(
        Method::GET,
        &format!("/app/installations/{}", c.installation_id),
        jwt,
        None,
    )?;
    let owner_id = installation["account"]["id"]
        .as_u64()
        .filter(|id| *id > 0)
        .ok_or("Installation has no account ID")?;
    if installation["id"].as_u64() != Some(c.installation_id)
        || installation["app_id"].as_u64() != Some(c.app_id)
        || !installation["account"]["login"]
            .as_str()
            .is_some_and(|s| s.eq_ignore_ascii_case(&c.owner))
        || installation.get("suspended_at") != Some(&Value::Null)
    {
        return Err(
            "Installation does not match the configured app and owner, or is suspended".into(),
        );
    }
    let access = if grant == Grant::Read {
        "read"
    } else {
        "write"
    };
    let mut request = json!({"permissions":{"pull_requests":access}});
    // GitHub must be able to read both refs when opening a private PR.
    if grant == Grant::Open {
        request["permissions"]["contents"] = json!("read");
    }
    if let Some(id) = pinned_id {
        request["repository_ids"] = json!([id]);
    } else {
        request["repositories"] = json!([name]);
    }
    let minted = t.request(
        Method::POST,
        &format!("/app/installations/{}/access_tokens", c.installation_id),
        jwt,
        Some(request),
    )?;
    let token = minted["token"]
        .as_str()
        .filter(|s| !s.is_empty())
        .ok_or("GitHub did not return an installation token")?
        .to_owned();
    let permissions = minted["permissions"]
        .as_object()
        .ok_or("GitHub did not return token permissions")?;
    if permissions.get("pull_requests").and_then(Value::as_str) != Some(access)
        || (grant == Grant::Open
            && permissions.get("contents").and_then(Value::as_str) != Some("read"))
        || permissions.iter().any(|(key, value)| {
            key != "pull_requests"
                && !(key == "metadata" && value.as_str() == Some("read"))
                && !(grant == Grant::Open && key == "contents" && value.as_str() == Some("read"))
        })
    {
        return Err("GitHub returned unexpected token permissions".into());
    }
    let repos = minted["repositories"]
        .as_array()
        .ok_or("GitHub did not return token repository scope")?;
    if repos.len() != 1 {
        return Err("GitHub returned an unexpected token repository scope".into());
    }
    let scoped = &repos[0];
    let scoped_id = scoped["id"]
        .as_u64()
        .filter(|id| *id > 0)
        .ok_or("GitHub returned an invalid repository ID")?;
    let expected = format!("{}/{}", c.owner, name);
    if pinned_id.is_some_and(|id| id != scoped_id)
        || !scoped["full_name"]
            .as_str()
            .is_some_and(|s| s.eq_ignore_ascii_case(&expected))
        || scoped["owner"]["id"].as_u64() != Some(owner_id)
        || !scoped["owner"]["login"]
            .as_str()
            .is_some_and(|s| s.eq_ignore_ascii_case(&c.owner))
    {
        return Err("Token scope does not match the selected repository and owner".into());
    }
    let repo = t.request(
        Method::GET,
        &format!("/repos/{}/{}", c.owner, name),
        &token,
        None,
    )?;
    if repo["id"].as_u64() != Some(scoped_id)
        || !repo["full_name"]
            .as_str()
            .is_some_and(|s| s.eq_ignore_ascii_case(&expected))
        || repo["owner"]["id"].as_u64() != Some(owner_id)
        || !repo["owner"]["login"]
            .as_str()
            .is_some_and(|s| s.eq_ignore_ascii_case(&c.owner))
    {
        return Err("Repository does not match the selected token scope and owner".into());
    }
    Ok((token, scoped_id))
}
fn pages(t: &impl Transport, path: &str, token: &str) -> Result<Value, String> {
    let mut all = Vec::new();
    for page in 1..=100 {
        let value = t.request(
            Method::GET,
            &format!("{path}?per_page=100&page={page}"),
            token,
            None,
        )?;
        let rows = value.as_array().ok_or("GitHub returned an invalid list")?;
        all.extend(rows.iter().cloned());
        if rows.len() < 100 {
            return Ok(Value::Array(all));
        }
    }
    Err("GitHub list exceeded 100 pages; results are incomplete".into())
}
fn body_stdin() -> Result<String, String> {
    let mut text = String::new();
    io::stdin()
        .take(1024 * 1024 + 1)
        .read_to_string(&mut text)
        .map_err(|_| "Cannot read comment from stdin".to_string())?;
    if text.trim().is_empty() || text.len() > 1024 * 1024 {
        return Err("Comment must be nonempty and at most 1 MiB".into());
    }
    Ok(text)
}
fn execute(
    t: &impl Transport,
    c: &Config,
    name: &str,
    repo_id: u64,
    token: &str,
    action: Action,
) -> Result<Value, String> {
    let repo = format!("/repos/{}/{}", c.owner, name);
    match action {
        Action::Verify => Ok(
            json!({"verified":true,"repository":format!("{}/{}",c.owner,name),"repository_id":repo_id,"installation_id":c.installation_id}),
        ),
        Action::Open {
            head,
            base,
            title,
            body_file,
            draft,
        } => {
            if head.is_empty()
                || base.is_empty()
                || head.contains(':')
                || base.contains(':')
                || title.trim().is_empty()
            {
                return Err("Head and base must name branches in the configured repository; title must be nonempty".into());
            }
            let body = fs::read_to_string(body_file)
                .map_err(|_| "Cannot read pull request body file".to_string())?;
            t.request(
                Method::POST,
                &format!("{repo}/pulls"),
                token,
                Some(json!({"head":head,"base":base,"title":title,"body":body,"draft":draft})),
            )
        }
        Action::Read { pr } if pr > 0 => {
            let reviews = pages(t, &format!("{repo}/pulls/{pr}/reviews"), token)?;
            let inline = pages(t, &format!("{repo}/pulls/{pr}/comments"), token)?;
            let comments = pages(t, &format!("{repo}/issues/{pr}/comments"), token)?;
            let mut threads = Vec::new();
            let mut cursor: Option<String> = None;
            for _ in 0..100 {
                let query = "query($owner:String!,$repo:String!,$number:Int!,$after:String){repository(owner:$owner,name:$repo){pullRequest(number:$number){reviewThreads(first:100,after:$after){nodes{id isResolved isOutdated path line originalLine comments(first:1){nodes{databaseId}}} pageInfo{hasNextPage endCursor}}}}}";
                let result = t.request(Method::POST,"/graphql",token,Some(json!({"query":query,"variables":{"owner":c.owner,"repo":name,"number":pr,"after":cursor}})))?;
                if result.get("errors").is_some() {
                    return Err("GitHub could not read review threads".into());
                }
                let data = &result["data"]["repository"]["pullRequest"]["reviewThreads"];
                threads.extend(
                    data["nodes"]
                        .as_array()
                        .ok_or("GitHub returned invalid review threads")?
                        .iter()
                        .cloned(),
                );
                if data["pageInfo"]["hasNextPage"].as_bool() == Some(false) {
                    return Ok(
                        json!({"reviews":reviews,"inline_comments":inline,"comments":comments,"threads":threads}),
                    );
                }
                cursor = Some(
                    data["pageInfo"]["endCursor"]
                        .as_str()
                        .filter(|s| !s.is_empty())
                        .ok_or("GitHub returned invalid thread pagination")?
                        .to_owned(),
                );
            }
            Err("GitHub threads exceeded 100 pages; results are incomplete".into())
        }
        Action::ReplyInline { pr, comment } if pr > 0 && comment > 0 => t.request(
            Method::POST,
            &format!("{repo}/pulls/{pr}/comments/{comment}/replies"),
            token,
            Some(json!({"body":body_stdin()?})),
        ),
        Action::Comment { pr } if pr > 0 => {
            // Confirm the issue number is a pull request before writing.
            t.request(Method::GET, &format!("{repo}/pulls/{pr}"), token, None)?;
            t.request(
                Method::POST,
                &format!("{repo}/issues/{pr}/comments"),
                token,
                Some(json!({"body":body_stdin()?})),
            )
        }
        _ => Err("Pull request and comment numbers must be positive".into()),
    }
}
fn default_config() -> Result<PathBuf, String> {
    std::env::var_os("SETUP_GITHUB_APP")
        .map(PathBuf::from)
        .or_else(|| {
            std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".config/setup/github-app.json"))
        })
        .ok_or_else(|| "Set --config or SETUP_GITHUB_APP".to_string())
}
pub(crate) fn use_repo_arg(repository: &str) -> Result<bool, String> {
    let c = config(&default_config()?)?;
    match c.repository {
        Some(r) if r.eq_ignore_ascii_case(repository) => Ok(false),
        Some(_) => Err("Selected repository differs from pinned repository".into()),
        None => Ok(true),
    }
}
pub fn run(args: Github) -> Result<(), String> {
    let config_path = match args.config {
        Some(path) => path,
        None => default_config()?,
    };
    let c = config(&config_path)?;
    let (name, pinned_id) = select_repository(&c, args.repo)?;
    let grant = match args.command {
        Action::Open { .. } => Grant::Open,
        Action::Verify | Action::Read { .. } => Grant::Read,
        _ => Grant::Discuss,
    };
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_err(|_| "System clock is before the Unix epoch")?
        .as_secs();
    let pem = key(&c.key)?;
    let signing =
        EncodingKey::from_rsa_pem(&pem).map_err(|_| "Signing key is not a valid RSA PEM key")?;
    let jwt = encode(
        &Header::new(Algorithm::RS256),
        &Claims {
            iat: now.saturating_sub(60),
            exp: now + 540,
            iss: c.app_id.to_string(),
        },
        &signing,
    )
    .map_err(|_| "Cannot sign GitHub App JWT")?;
    let client = Client::builder()
        .user_agent("setup-github-app")
        .redirect(Policy::none())
        .timeout(std::time::Duration::from_secs(30))
        .build()
        .map_err(|_| "Cannot initialize HTTPS client")?;
    let http = Http(client);
    let (token, repo_id) = authenticate(&http, &c, &name, pinned_id, &jwt, grant)?;
    let result = execute(&http, &c, &name, repo_id, &token, args.command)?;
    println!(
        "{}",
        serde_json::to_string_pretty(&result).map_err(|_| "Cannot serialize result")?
    );
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{cell::RefCell, collections::VecDeque};
    struct Fake {
        replies: RefCell<VecDeque<Value>>,
        calls: RefCell<Vec<(Method, String, Option<Value>)>>,
    }
    impl Fake {
        fn new(replies: Vec<Value>) -> Self {
            Self {
                replies: RefCell::new(replies.into()),
                calls: RefCell::new(Vec::new()),
            }
        }
    }
    impl Transport for Fake {
        fn request(
            &self,
            method: Method,
            path: &str,
            _: &str,
            body: Option<Value>,
        ) -> Result<Value, String> {
            self.calls
                .borrow_mut()
                .push((method, path.to_owned(), body));
            self.replies
                .borrow_mut()
                .pop_front()
                .ok_or("unexpected request".into())
        }
    }
    fn fixture() -> Config {
        Config {
            app_id: 1,
            installation_id: 2,
            owner: "example-org".into(),
            repository: Some("sample".into()),
            repository_id: Some(3),
            key: Key {
                path: None,
                op_reference: Some("op://test/key/value".into()),
            },
        }
    }
    fn installation() -> Value {
        json!({"id":2,"app_id":1,"account":{"login":"example-org","id":4},"suspended_at":null})
    }
    fn repo() -> Value {
        json!({"id":3,"full_name":"example-org/sample","owner":{"login":"example-org","id":4}})
    }
    fn minted(access: &str) -> Value {
        json!({"token":"fake","permissions":{"pull_requests":access,"metadata":"read"},"repositories":[repo()]})
    }
    #[test]
    fn selected_repo_is_scoped_and_verified_with_read_permissions() {
        let fake = Fake::new(vec![installation(), minted("read"), repo()]);
        assert_eq!(
            authenticate(&fake, &fixture(), "sample", None, "jwt", Grant::Read).unwrap(),
            ("fake".into(), 3)
        );
        let calls = fake.calls.borrow();
        assert_eq!(
            calls[1].2.as_ref().unwrap(),
            &json!({"repositories":["sample"],"permissions":{"pull_requests":"read"}})
        );
    }
    #[test]
    fn pinned_repo_requests_id_and_write_permission() {
        let fake = Fake::new(vec![installation(), minted("write"), repo()]);
        assert!(authenticate(&fake, &fixture(), "sample", Some(3), "jwt", Grant::Discuss).is_ok());
        assert_eq!(
            fake.calls.borrow()[1].2.as_ref().unwrap(),
            &json!({"repository_ids":[3],"permissions":{"pull_requests":"write"}})
        );
    }
    #[test]
    fn only_open_can_read_refs() {
        let mut token = minted("write");
        token["permissions"]["contents"] = json!("read");
        let fake = Fake::new(vec![installation(), token.clone(), repo()]);
        assert!(authenticate(&fake, &fixture(), "sample", Some(3), "jwt", Grant::Open).is_ok());
        assert_eq!(
            fake.calls.borrow()[1].2.as_ref().unwrap()["permissions"],
            json!({"contents":"read","pull_requests":"write"})
        );
        let fake = Fake::new(vec![installation(), token]);
        assert!(authenticate(&fake, &fixture(), "sample", Some(3), "jwt", Grant::Discuss).is_err());
    }
    #[test]
    fn selection_requires_a_name_and_rejects_pinned_override() {
        let mut c = fixture();
        assert!(select_repository(&c, Some("other".into())).is_err());
        c.repository = None;
        c.repository_id = None;
        assert!(select_repository(&c, None).is_err());
        assert!(select_repository(&c, Some("../other".into())).is_err());
        assert_eq!(
            select_repository(&c, Some("sample".into())).unwrap(),
            ("sample".into(), None)
        );
    }
    #[test]
    fn bad_installation_stops_before_token_creation() {
        let mut i = installation();
        i["account"]["id"] = Value::Null;
        let fake = Fake::new(vec![i]);
        assert!(authenticate(&fake, &fixture(), "sample", None, "jwt", Grant::Read).is_err());
        assert_eq!(fake.calls.borrow().len(), 1);
    }
    #[test]
    fn rejects_unexpected_scope_and_permissions_before_repository_request() {
        for bad in [
            json!([]),
            json!([repo(), repo()]),
            json!([{"id":3,"full_name":"example-org/sample","owner":{"id":99,"login":"example-org"}}]),
        ] {
            let mut m = minted("read");
            m["repositories"] = bad;
            let fake = Fake::new(vec![installation(), m]);
            assert!(authenticate(&fake, &fixture(), "sample", None, "jwt", Grant::Read).is_err());
            assert_eq!(fake.calls.borrow().len(), 2);
        }
        let mut m = minted("read");
        m["permissions"]["contents"] = json!("write");
        let fake = Fake::new(vec![installation(), m]);
        assert!(authenticate(&fake, &fixture(), "sample", None, "jwt", Grant::Read).is_err());
    }
    #[test]
    fn repository_identity_must_match_token_and_installation() {
        for bad in [
            json!({"id":4,"full_name":"example-org/sample","owner":{"id":4,"login":"example-org"}}),
            json!({"id":3,"full_name":"example-org/sample","owner":{"id":99,"login":"example-org"}}),
        ] {
            let fake = Fake::new(vec![installation(), minted("read"), bad]);
            assert!(
                authenticate(&fake, &fixture(), "sample", Some(3), "jwt", Grant::Read).is_err()
            );
        }
    }
    #[test]
    fn rejects_cross_repository_pull_request_head() {
        let fake = Fake::new(vec![]);
        let action = Action::Open {
            head: "other:branch".into(),
            base: "main".into(),
            title: "title".into(),
            body_file: "unused".into(),
            draft: false,
        };
        assert!(execute(&fake, &fixture(), "sample", 3, "fake", action).is_err());
        assert!(fake.calls.borrow().is_empty());
    }
    #[test]
    fn reads_resolved_and_unresolved_thread_status() {
        let fake = Fake::new(vec![
            json!([]),
            json!([]),
            json!([]),
            json!({"data":{"repository":{"pullRequest":{"reviewThreads":{"nodes":[{"isResolved":false},{"isResolved":true}],"pageInfo":{"hasNextPage":false}}}}}}),
        ]);
        let output = execute(
            &fake,
            &fixture(),
            "sample",
            3,
            "fake",
            Action::Read { pr: 7 },
        )
        .unwrap();
        assert_eq!(output["threads"][0]["isResolved"], false);
        assert_eq!(output["threads"][1]["isResolved"], true);
        let calls = fake.calls.borrow();
        assert!(
            calls[3].2.as_ref().unwrap()["query"]
                .as_str()
                .unwrap()
                .contains("isResolved")
        );
    }
}
