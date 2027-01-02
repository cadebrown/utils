# Embedded in a Nix launcher with immutable program paths. Only fixed,
# non-project identity and metadata reads get automatic vault access.
# Login, help, aliases, builds, hooks, alternate hosts and every other
# command stay native. Never retry a failed request with another account.
native_only() { exec "$native" "$@"; }
[[ ${SETUP_NATIVE_AUTH:-0} != 1 ]] || native_only "$@"
case "$client" in
  cf|wrangler)
    [[ -z ${CLOUDFLARE_API_TOKEN:-}${CLOUDFLARE_API_KEY:-}${CF_API_TOKEN:-}${CF_API_KEY:-} ]] || native_only "$@"
    case "$client:${1-}:${2-}:${3-}:$#" in
      cf:auth:whoami::2|cf:auth:whoami:--json:3|cf:user:tokens:verify:3|cf:accounts:list::2|\
      cf:d1:list::2|cf:d1:list:--json:3|wrangler:whoami:::1|wrangler:whoami:--json::2|\
      wrangler:d1:list::2|wrangler:d1:list:--json:3|wrangler:r2:bucket:list:3) ;;
      *) native_only "$@" ;;
    esac
    # Ignore project configuration for these account-wide reads. For
    # project-specific work the caller uses an explicit setup auth run.
    cd /
    if [[ -n ${CLOUDFLARE_ACCOUNT_ID:-} ]]; then
      [[ $CLOUDFLARE_ACCOUNT_ID =~ ^[0-9a-fA-F]{32}$ ]] || { echo 'Invalid Cloudflare account ID' >&2; exit 2; }
      exec "$setup" auth run --machine "$route" -- /usr/bin/env "CLOUDFLARE_ACCOUNT_ID=$CLOUDFLARE_ACCOUNT_ID" "$native" "$@"
    fi
    exec "$setup" auth run --machine "$route" -- "$native" "$@"
    ;;
  glab)
    [[ -z ${GITLAB_TOKEN:-}${GITLAB_ACCESS_TOKEN:-}${OAUTH_TOKEN:-}${CI_JOB_TOKEN:-} ]] || native_only "$@"
    [[ ${GITLAB_HOST:-gitlab.com} == gitlab.com && ${GL_HOST:-gitlab.com} == gitlab.com ]] || native_only "$@"
    case "${1-}" in
      api) [[ ${2-} =~ ^/?(user|projects/[0-9]+)$ ]] || native_only "$@" ;;
      auth) [[ ${2-} == status ]] || native_only "$@" ;;
      *) native_only "$@" ;;
    esac
    case "$#:${3-}:${4-}" in
      2::|3:--hostname=gitlab.com:|4:--hostname:gitlab.com) ;;
      *) native_only "$@" ;;
    esac
    cd /
    exec "$setup" auth run --machine "$route" -- "$native" "$1" "$2" --hostname gitlab.com
    ;;
  *) exit 2 ;;
esac
