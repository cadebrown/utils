#!/bin/sh
set -eu
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
case "${1-}" in
  --google|'') ;;
  *) echo "usage: sh test.sh [--google]" >&2; exit 2 ;;
esac
for tool in jq memex cf cloudflared ${1:+gwscli}; do
  command -v "$tool" >/dev/null || { echo "Missing test dependency: $tool" >&2; exit 1; }
done
umask 077
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
export HOME="$work/mock home"
mkdir -p "$HOME/.memex" "$HOME/.claude/projects/sample"
cp "$here/memex.toml" "$HOME/.memex/config.toml"
isolated() {
  env -i HOME="$HOME" PATH="$PATH" "$@"
}

isolated cf --version
mkdir public
printf '<p>sample</p>\n' > public/index.html
isolated cf deploy ./public --dry-run
cmp public/index.html .cloudflare/output/v1/workers/default/assets/index.html
isolated cloudflared --version
isolated memex --version
if [ "${1-}" = --google ]; then
  isolated gwscli version
  isolated gwscli drive search_files --schema > schema.json
  jq -e '.properties | has("files")' schema.json >/dev/null
fi

jq -e '(.google | length == 9) and all(.google[]; startswith("https://") and endswith(".googleapis.com/mcp/v1"))' \
  "$here/mcp-endpoints.json" >/dev/null
jq -e '.googleCloud == {
  "cloud-run": "https://run.googleapis.com/mcp",
  "cloud-resmgr": "https://cloudresourcemanager.googleapis.com/mcp",
  "cloud-storage": "https://storage.googleapis.com/storage/mcp",
  "bigquery": "https://bigquery.googleapis.com/mcp"
}' "$here/mcp-endpoints.json" >/dev/null
if sh "$here/discover-workspace.sh" unknown-service 2> error; then
  echo "Invalid service accepted" >&2
  exit 1
fi
grep -q 'unknown Workspace service' error

cat > ingress.yml <<'YAML'
ingress:
  - hostname: test.example.invalid
    service: http://127.0.0.1:8787
  - service: http_status:404
YAML
isolated cloudflared tunnel --config "$work/ingress.yml" ingress validate
isolated cloudflared tunnel --config "$work/ingress.yml" ingress rule https://test.example.invalid > app
isolated cloudflared tunnel --config "$work/ingress.yml" ingress rule https://other.example.invalid > fallback
grep -q 'service: http://127.0.0.1:8787' app
grep -q 'service: http_status:404' fallback

record="$HOME/.claude/projects/sample/sample.jsonl"
cat > "$record" <<'JSON'
{"type":"user","uuid":"22222222-2222-2222-2222-222222222222","sessionId":"sample","timestamp":"2026-01-01T01:00:00Z","cwd":"/example/sample","message":{"role":"user","content":"Choose glacierblue for the sample palette."}}
JSON
isolated memex index --only-source claude --no-embeddings --non-interactive
search() {
  isolated memex search "$1" --non-interactive --machine local --mode lexical \
    --unique-session --limit 5 --format json --fields session_id,source,ts,snippet > result
}
search glacierblue
jq -e 'length == 1 and .[0].source == "claude" and .[0].session_id == "sample"' result >/dev/null
isolated memex session sample --non-interactive --machine local --limit 6 --max-chars 3000 > page
jq -se '.[0].record.text == "Choose glacierblue for the sample palette."' page >/dev/null
cat >> "$record" <<'JSON'
{"type":"user","uuid":"33333333-3333-3333-3333-333333333333","sessionId":"sample","timestamp":"2026-01-01T01:02:00Z","cwd":"/example/sample","message":{"role":"user","content":"Add coralrose as an accent."}}
JSON
search coralrose
jq -e 'length == 0' result >/dev/null
isolated memex index --only-source claude --no-embeddings --non-interactive
search coralrose
jq -e 'length == 1 and (.[0].snippet | contains("coralrose"))' result >/dev/null
echo 'Integration checks passed'
