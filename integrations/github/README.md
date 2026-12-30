# GitHub App for a repository

This on-demand CLI uses a private GitHub App installation as its own identity. It does not use personal GitHub CLI authentication or alter global Git settings. The app can open pull requests and participate in their discussion; it cannot merge or approve through this CLI. Branches must already exist on GitHub. This command does not push them.

## Register and install

1. Register a **private** GitHub App for your account or organization. Disable the webhook. Give the App **Pull requests read and write** and **Contents read-only**. GitHub supplies Metadata read. Opening a private PR needs access to both refs. Select only the intended repository when installing it. Organization policies and branch protection still apply. Pull request write is a broad GitHub permission: an actor holding the key or token can use more API operations than this CLI exposes.
2. Generate the app's private key and store it in 1Password. Obtain the app ID, installation ID, repository owner/name, and numeric repository ID from GitHub. Never commit a private key or access token. See GitHub's [registration instructions](https://docs.github.com/en/apps/creating-github-apps/registering-a-github-app/registering-a-github-app) and [installation authentication](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/authenticating-as-a-github-app-installation).
3. Copy `example.json` into your private configuration and fill in your values. The file contains identifiers and a secret reference, not the key. Select it using `--config FILE` or `SETUP_GITHUB_APP`; otherwise the CLI reads `~/.config/setup/github-app.json`. It reads an `op://` reference on demand with the signed-in 1Password CLI. Alternatively use `"key": { "path": "/absolute/path/to/key.pem" }`; on Unix the final path must be a non-symlink regular file owned by the effective user with no group or other access. Protect its parent directory too.
4. Run `setup github verify`. This checks the configured app and installation, requests an installation token scoped to the numeric repository ID, verifies the returned scope and permissions, then verifies the returned repository identity. Read and verify request pull request read permission. Opening and commenting request pull request write. Only opening a PR also requests Contents read. Errors do not fall back to another identity. No token or key is printed or written to disk. Each invocation requests a new short-lived token.

### Find IDs and prepare multiple repository configs

On the app's GitHub settings page, copy **App ID**. On the installation settings page, the browser URL ends in the numeric installation ID (`/installations/INSTALLATION_ID`). To find a numeric repository ID, an operator can independently run `gh api repos/OWNER/REPOSITORY --jq .id` using an account allowed to see that repository; this bootstrap lookup is separate from `setup github` and does not change its authentication. Alternatively obtain the ID from the repository REST response. Repeat for each repository. Make a separate copy of `example.json` per repository, filling in that repository's owner, name and ID; the same app ID, installation ID and key reference may be used only where that installation actually covers the selected repository. Run `setup github --config /private/path/first.json verify` and then verify the second file separately before any writes. The installation must belong to the configured repository owner. GitHub's [repository endpoint](https://docs.github.com/en/rest/repos/repos#get-a-repository) documents the response.

### Select a repository at invocation time

If an installation covers multiple repositories, `account-example.json` illustrates an alternative configuration that fixes the owner but omits both `repository` and `repository_id`. Supply a single repository name on each call, for example:

```sh
setup github --config /private/path/account.json --repo sample-project verify
setup github --config /private/path/account.json --repo sample-project read --pr 42
```

The tool requests a token restricted to that one name, checks GitHub returned precisely one matching repository and the requested permissions, and confirms the repository ID and owner against both the installation and repository API response. A pinned configuration rejects `--repo`, even if the name matches. Installation grants and organization policy still limit access. Unlike a pinned configuration, this mode does not protect against a repository being deleted and recreated with the same name.

## Use

```sh
setup github read --pr 42
setup github open --head agent/example --base main --title 'Example change' --body-file /path/to/pr-body.md --draft
printf '%s\n' 'Thank you; fixed in the latest commit.' | setup github reply-inline --pr 42 --comment 123
printf '%s\n' 'Ready for another look.' | setup github comment --pr 42
```

`read` returns JSON containing reviews, inline comments, general comments, and review thread resolution metadata, including GitHub’s `isResolved` for each thread. The thread's first comment `databaseId` identifies the top-level inline comment for `reply-inline`; GitHub threads general comments as timeline entries rather than inline replies. List pagination is followed up to 100 pages and fails rather than presenting a truncated result. A pull request body is read from a file; comment text is read from standard input. Do not pass secrets as command arguments or post them in comments. Opening and commenting create external writes and notifications; only invoke them when authorized. Exit status is zero on success and nonzero on configuration, authentication, API, or input failure.

## Recovery and limits

The signing key is a powerful credential for every installation of the app. Restrict who can access it, use selected-repository installation, and rotate the key or uninstall the app if compromised. Revoke a live installation token through GitHub if necessary. Remove the local configuration to stop using this client. GitHub controls installation and token lifetime; the tool makes no persistent credential or background service. Only GitHub.com is supported. No webhook, merge, review approval, push, arbitrary API route, alternate API host, or personal-token fallback is provided. See the [installation token documentation](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-an-installation-access-token-for-a-github-app) and [pull request comment API](https://docs.github.com/en/rest/pulls/comments).

## Move an existing key into 1Password

After enrolling the 1Password desktop app and signing in to its CLI, run the migration preflight with a private config, an explicit vault, and a new item title:

```sh
python3 integrations/github/migrate-key.py --config /private/path/github-app.json --vault VAULT_ID --title 'GitHub App signing key'
```

The default is a dry run. It checks the protected source file and destination, but creates no item and changes no config. After reviewing the destination and authorizing the external write, repeat with `--apply`. The script creates a concealed field using a JSON template on standard input, verifies the retrieved bytes against the source, and atomically replaces only the config's `key` value with the resulting reference. It retains the original key file. It refuses an existing item of the same title, including archived items, a source inside a Git checkout, an insecure source, or a changed config. Git and an unlocked `op` CLI are required. The key is never passed in command arguments or printed.

If creation succeeds but verification or switching fails, the config stays on the original path and a new item may remain; inspect it in 1Password before retrying. The duplicate check and final config comparison cannot exclude another process creating an item or changing the file in the brief interval after each check, so avoid concurrent edits during migration. Validate with `setup github verify` before considering any later retirement of the source file. This migration has synthetic fake-CLI tests; a real 1Password migration must be tested separately in the intended account.

The stdin template follows [1Password's item-creation documentation](https://www.1password.dev/cli/item-create/).
