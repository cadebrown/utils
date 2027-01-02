//! Share one CLI sign-in with every MCP client, without storing a token.
//!
//! `mcp-header` prints request headers for one fixed provider. `mcp-proxy`
//! bridges a stdio MCP client to one fixed hosted endpoint and attaches fresh
//! headers itself, for clients that cannot run a header command. Credentials
//! come only from the provider's own CLI or token store, never from arguments,
//! and go only to the endpoint reserved for that provider.
use clap::{Args, ValueEnum};
use serde_json::{Value, json};
use std::{
    env,
    io::{self, BufRead, BufReader, IsTerminal, Write},
    path::PathBuf,
    time::{Duration, Instant},
};

const ENDPOINTS: &str = include_str!("../../../integrations/mcp-endpoints.json");

#[derive(Clone, Copy, ValueEnum, PartialEq, Debug)]
pub enum Provider {
    Github,
    GoogleCloud,
    GoogleWorkspace,
    Huggingface,
}

#[derive(Args)]
pub struct HeaderOptions {
    provider: Provider,
}

#[derive(Args)]
pub struct ProxyOptions {
    /// Selected server name, for example github or google-drive
    server: String,
}

fn fail(message: &str) -> io::Error {
    io::Error::other(message.to_owned())
}

fn capture(provider: &str, args: &[&str]) -> io::Result<String> {
    let bytes = crate::integrations::mcp_probe(provider, args)
        .map_err(|_| fail("provider unavailable or signed out"))?;
    String::from_utf8(bytes)
        .map(|s| s.trim().to_owned())
        .map_err(|_| fail("unexpected provider output"))
}

fn token_ok(t: &str) -> bool {
    t.len() >= 16 && t.bytes().all(|b| b.is_ascii_graphic())
}

fn home() -> io::Result<PathBuf> {
    env::var_os("HOME")
        .map(PathBuf::from)
        .filter(|h| h.is_absolute())
        .ok_or_else(|| fail("HOME must be an absolute path"))
}

fn epoch(text: &str) -> Option<i64> {
    time::OffsetDateTime::parse(text, &time::format_description::well_known::Rfc3339)
        .ok()
        .map(|t| t.unix_timestamp())
}

fn now() -> i64 {
    time::OffsetDateTime::now_utc().unix_timestamp()
}

fn workspace_token(renew: bool) -> io::Result<String> {
    let base = if cfg!(target_os = "macos") {
        home()?.join("Library/Application Support/gwscli")
    } else {
        env::var_os("XDG_CONFIG_HOME")
            .map(PathBuf::from)
            .filter(|p| p.is_absolute())
            .unwrap_or(home()?.join(".config"))
            .join("gwscli")
    };
    let read = || -> Option<(String, i64)> {
        let v: Value =
            serde_json::from_slice(&std::fs::read(base.join("token.json")).ok()?).ok()?;
        let t = &v["token"];
        Some((
            t["access_token"].as_str()?.to_owned(),
            epoch(t["expiry"].as_str()?)?,
        ))
    };
    match read() {
        Some((token, expiry)) if !renew && expiry - now() > 300 && token_ok(&token) => Ok(token),
        _ => {
            // Renew through gwscli's own stored grant. This never opens a browser.
            capture("google", &["auth", "refresh"])?;
            match read() {
                Some((token, expiry)) if expiry - now() > 60 && token_ok(&token) => Ok(token),
                _ => Err(fail(
                    "Google Workspace is signed out. Run setup login google",
                )),
            }
        }
    }
}

fn headers(provider: Provider, renew: bool) -> io::Result<Value> {
    let bearer = |t: String| {
        if token_ok(&t) {
            Ok(json!({ "Authorization": format!("Bearer {t}") }))
        } else {
            Err(fail("provider returned no usable credential"))
        }
    };
    match provider {
        Provider::Github => bearer(capture(
            "github",
            &["auth", "token", "--hostname", "github.com"],
        )?),
        Provider::Huggingface => bearer(capture("huggingface", &["auth", "token"])?),
        Provider::GoogleWorkspace => bearer(workspace_token(renew)?),
        Provider::GoogleCloud => bearer(capture("google-cloud", &["auth", "print-access-token"])?),
    }
}

pub fn header(options: HeaderOptions) -> io::Result<bool> {
    if io::stdout().is_terminal() {
        return Err(fail(
            "MCP headers require a client pipe. Use setup agents mcp-auth for status.",
        ));
    }
    let value = headers(options.provider, false)?;
    println!("{value}");
    Ok(true)
}

/// Report whether each shared sign-in can mint MCP headers. Never prints a token.
pub fn auth_status() -> io::Result<bool> {
    let mut ok = true;
    for (name, provider) in [
        ("github", Provider::Github),
        ("google-cloud", Provider::GoogleCloud),
        ("google-workspace", Provider::GoogleWorkspace),
        ("huggingface", Provider::Huggingface),
    ] {
        match headers(provider, false) {
            Ok(_) => println!("{name}\tready"),
            Err(error) => {
                ok = false;
                println!("{name}\t{error}");
            }
        }
    }
    println!("cloudflare\tneeds a client OAuth sign-in or a Cloudflare API token");
    println!("1password\tneeds the desktop app unlocked");
    Ok(ok)
}

/// Reserved endpoint and credential source for each selected server name.
fn route(server: &str) -> Option<(String, Provider)> {
    let endpoints: Value = serde_json::from_str(ENDPOINTS).ok()?;
    let text = |v: &Value| v.as_str().map(str::to_owned);
    match server {
        "github" => Some((
            "https://api.githubcopilot.com/mcp/".into(),
            Provider::Github,
        )),
        "huggingface" => Some(("https://huggingface.co/mcp".into(), Provider::Huggingface)),
        _ => {
            if let Some(key) = server.strip_prefix("google-") {
                return Some((text(&endpoints["google"][key])?, Provider::GoogleWorkspace));
            }
            Some((
                text(&endpoints["googleCloud"][server])?,
                Provider::GoogleCloud,
            ))
        }
    }
}

/// Custom display names are fine, but a reserved name cannot select another service.
pub(crate) fn allows_proxy(display_name: &str, canonical: &str) -> bool {
    const RESERVED: &str = include_str!("../../../integrations/mcp-reserved.json");
    let Ok(unsigned) = serde_json::from_str::<Vec<&str>>(RESERVED) else {
        return false;
    };
    route(canonical).is_some()
        && (display_name == canonical
            || (route(display_name).is_none() && !unsigned.contains(&display_name)))
}

struct Bridge {
    url: String,
    provider: Provider,
    http: reqwest::blocking::Client,
    cached: Option<(Value, Instant)>,
    session: Option<String>,
    protocol: Option<String>,
}

impl Bridge {
    fn auth(&mut self, renew: bool) -> io::Result<Value> {
        if !renew
            && let Some((h, at)) = &self.cached
            && at.elapsed() < Duration::from_secs(240)
        {
            return Ok(h.clone());
        }
        self.cached = None;
        let h = headers(self.provider, renew)?;
        self.cached = Some((h.clone(), Instant::now()));
        Ok(h)
    }

    fn post(&mut self, body: &str, renew: bool) -> io::Result<reqwest::blocking::Response> {
        let auth = self.auth(renew)?;
        let mut req = self
            .http
            .post(&self.url)
            .header("Content-Type", "application/json")
            .header("Accept", "application/json, text/event-stream")
            .body(body.to_owned());
        for (k, v) in auth.as_object().into_iter().flatten() {
            req = req.header(k.as_str(), v.as_str().unwrap_or_default());
        }
        if let Some(protocol) = &self.protocol {
            req = req.header("MCP-Protocol-Version", protocol.as_str());
        }
        if let Some(id) = &self.session {
            req = req.header("Mcp-Session-Id", id.as_str());
        }
        req.send().map_err(|_| fail("MCP endpoint unreachable"))
    }

    fn forward(&mut self, line: &str, out: &mut impl Write) -> io::Result<bool> {
        let request: Value =
            serde_json::from_str(line).map_err(|_| fail("invalid JSON-RPC input"))?;
        let method = request["method"].as_str();
        let init = method == Some("initialize");
        let id = request.get("id").filter(|_| method.is_some());
        if init {
            self.session = None;
            self.protocol = None;
            self.cached = None;
        }
        let mut response = self.post(line, false)?;
        if response.status().as_u16() == 401 {
            self.cached = None;
            // Never replay a tool invocation that might already have been acted on.
            if matches!(
                method,
                Some(
                    "initialize"
                        | "ping"
                        | "tools/list"
                        | "resources/list"
                        | "resources/templates/list"
                        | "prompts/list"
                )
            ) {
                response = self.post(line, true)?;
            }
        }
        let status = response.status();
        if !status.is_success() {
            if let Some(id) = id {
                let reply = json!({"jsonrpc":"2.0","id":id,"error":{"code":-32000,"message":format!("HTTP {}",status.as_u16())}});
                writeln!(out, "{reply}")?;
                out.flush()?;
            }
            if status.as_u16() == 404 && self.session.is_some() {
                // Close stdio: the client must renegotiate, never replay the call.
                return Ok(false);
            }
            return Ok(true);
        }
        let Some(id) = id else { return Ok(true) };
        if status.as_u16() == 202 {
            return Err(fail("MCP response did not contain a reply"));
        }
        let session = response
            .headers()
            .get("mcp-session-id")
            .and_then(|v| v.to_str().ok())
            .map(str::to_owned);
        let stream = response
            .headers()
            .get("content-type")
            .and_then(|v| v.to_str().ok())
            .is_some_and(|t| t.starts_with("text/event-stream"));
        let result = read_reply(BufReader::new(response), stream, id, out)?;
        if init && result.get("result").is_some() {
            self.protocol = result["result"]["protocolVersion"]
                .as_str()
                .map(str::to_owned);
            self.session = session;
        }
        writeln!(out, "{result}")?;
        out.flush()?;
        Ok(true)
    }
}

// MCP over stdio uses one compact JSON object per line. HTTP events can
// span multiple data lines and the server may keep the stream open.
fn read_reply(
    mut input: impl BufRead,
    stream: bool,
    id: &Value,
    out: &mut impl Write,
) -> io::Result<Value> {
    let parse = |text: &str| -> io::Result<Value> {
        let v: Value = serde_json::from_str(text).map_err(|_| fail("invalid MCP response"))?;
        if v["jsonrpc"] != "2.0" {
            return Err(fail("unexpected MCP version"));
        }
        Ok(v)
    };
    let is_reply = |v: &Value| {
        v.get("id") == Some(id)
            && v.get("method").is_none()
            && (v.get("result").is_some() ^ v.get("error").is_some())
    };
    if !stream {
        let mut body = String::new();
        input
            .read_to_string(&mut body)
            .map_err(|_| fail("incomplete MCP response"))?;
        let reply = parse(&body)?;
        return if is_reply(&reply) {
            Ok(reply)
        } else {
            Err(fail("unexpected MCP reply"))
        };
    }
    let mut data = String::new();
    let mut line = String::new();
    loop {
        line.clear();
        let eof = input
            .read_line(&mut line)
            .map_err(|_| fail("incomplete MCP stream"))?
            == 0;
        let line = line.trim_end_matches(['\r', '\n']);
        if let Some(rest) = line.strip_prefix("data:") {
            data.push_str(rest.strip_prefix(' ').unwrap_or(rest));
            data.push('\n');
        } else if line.is_empty() && !data.trim().is_empty() {
            let v = parse(&data)?;
            if is_reply(&v) {
                return Ok(v);
            }
            if v.get("method").is_none() || v.get("id").is_some() {
                return Err(fail("unsupported MCP stream message"));
            }
            writeln!(out, "{v}")?;
            out.flush()?;
            data.clear();
        }
        if eof {
            return Err(fail("missing MCP reply"));
        }
    }
}

fn http_client() -> io::Result<reqwest::blocking::Client> {
    reqwest::blocking::Client::builder()
        .redirect(reqwest::redirect::Policy::none())
        .connect_timeout(Duration::from_secs(15))
        .timeout(Duration::from_secs(300))
        .build()
        .map_err(|_| fail("HTTP client unavailable"))
}

pub fn proxy(options: ProxyOptions) -> io::Result<bool> {
    let (url, provider) = route(&options.server).ok_or_else(|| fail("Unknown MCP server"))?;
    let http = http_client()?;
    let mut bridge = Bridge {
        url,
        provider,
        http,
        cached: None,
        session: None,
        protocol: None,
    };
    let mut out = io::stdout().lock();
    for line in io::stdin().lock().lines() {
        let line = line?;
        if line.trim().is_empty() {
            continue;
        }
        let error = match bridge.forward(&line, &mut out) {
            Ok(true) => continue,
            Ok(false) => break,
            Err(e) => e,
        };
        // Report to the client when a request id exists. Never echo a token.
        if let Some(id) = serde_json::from_str::<Value>(&line)
            .ok()
            .and_then(|v| v.get("id").cloned())
        {
            let reply = json!({"jsonrpc":"2.0","id":id,"error":{"code":-32001,"message":error.to_string()}});
            writeln!(out, "{reply}")?;
            out.flush()?;
        }
    }
    Ok(true)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn stream_ends_at_its_matching_reply() {
        let mut out = vec![];
        let data = concat!(
            ": ping\r\n\r\n",
            "data: {\"jsonrpc\":\"2.0\",\n",
            "data: \"method\":\"notifications/progress\"}\n\n",
            "data: {\"jsonrpc\":\"2.0\",\"id\":4,\"result\":{}}\n\n",
            "data: invalid trailing message\n\n"
        );
        let result = read_reply(data.as_bytes(), true, &json!(4), &mut out).unwrap();
        assert_eq!(result["id"], 4);
        assert_eq!(
            serde_json::from_slice::<Value>(&out).unwrap()["method"],
            "notifications/progress"
        );
    }

    #[test]
    fn invalid_streams_and_other_ids_have_no_output() {
        for text in [
            "data: secret-like-data\n\n",
            "data: {\"jsonrpc\":\"2.0\",\"id\":5,\"result\":{}}\n\n",
        ] {
            let mut out = vec![];
            let e = read_reply(text.as_bytes(), true, &json!(4), &mut out).unwrap_err();
            assert!(!e.to_string().contains("secret-like-data"));
            assert!(out.is_empty());
        }
        let v = read_reply(
            br#"{"jsonrpc":"2.0","id":"a","result":{"ok":true}}"#.as_slice(),
            false,
            &json!("a"),
            &mut Vec::new(),
        )
        .unwrap();
        assert_eq!(v["result"]["ok"], true);
    }

    #[test]
    fn rfc3339_with_offsets() {
        assert_eq!(epoch("1970-01-01T00:00:00Z"), Some(0));
        assert_eq!(epoch("2000-02-29T12:00:00.5Z"), Some(951_825_600));
        assert_eq!(epoch("2000-02-29T07:00:00-05:00"), Some(951_825_600));
        assert_eq!(epoch("2000-02-29T17:30:00+05:30"), Some(951_825_600));
        assert_eq!(epoch("garbage"), None);
    }

    #[test]
    fn each_server_has_one_reserved_route() {
        assert_eq!(route("github").unwrap().1, Provider::Github);
        assert_eq!(route("google-drive").unwrap().1, Provider::GoogleWorkspace);
        assert_eq!(
            route("google-people").unwrap().0,
            "https://people.googleapis.com/mcp/v1"
        );
        assert_eq!(route("bigquery").unwrap().1, Provider::GoogleCloud);
        assert!(
            route("cloudflare").is_none()
                && route("google-nope").is_none()
                && route("../x").is_none()
        );
    }
}
