# Customs

Outbound secret gate and destructive-command gate.

Customs fires on `PreToolUse` for `Bash` and `WebFetch`. It makes two checks. The destructive-command gate is described in [Destructive commands](#destructive-commands). The secret gate works like this: when a call carries a secret-shaped literal, it checks where the call is headed and asks (or denies) if that host is not where that kind of secret goes. A GitHub token to `api.github.com` passes; the same token to a paste site asks. It is the counterpart to warden, which guards what comes in: customs guards what goes out. Customs does nothing until you enable it. Once customs is enabled, both checks run; set `customs.destructive.enabled: false` to keep only the secret gate.

Customs is a sibling plugin to [`ecosystem`](../../) and assumes the Onlooker observability substrate (`~/.onlooker/`) is present. The full design and reasoning live in the [design spec](../../docs/superpowers/specs/2026-10-25-customs-outbound-gate-design.md).

## How it works

| Hook | Surface | What Customs does |
|------|---------|-------------------|
| `PreToolUse` | `Bash` | Runs the destructive-command gate first. Then checks the command for a network tool. With none, exits before any detection runs. With one, scans the command for secret-shaped literals and decides on the hosts it finds. |
| `PreToolUse` | `WebFetch` | Scans the URL, and treats its host as the destination. The prompt is not scanned, because WebFetch never sends it to that host. |

Both checks can fire on one call. Customs then returns a single decision: `deny` wins over `ask`, and both reasons are shown.

Network tools are `curl`, `wget`, `http`, `https`, `xh`, `nc`, `ncat`, `ssh`, `scp`, `sftp`, `rsync`, `gh api`, and `git` when the command writes out an `http(s)://`, `ssh://` or `user@host:` remote. A tool named by path, such as `/usr/bin/curl`, counts too, and so does one opened by a quote or a backslash (`sh -c 'curl …'`, `"curl"`, `\curl`). A quoted mention such as `git commit -m 'curl is great'` therefore runs detection as well; it asks only if a secret is also present. A secret in a command with no network tool passes: that covers `export`, an `echo` into `.env`, and `op` writes. Customs guards egress, not storage.

### Decision flow

1. A Bash call with no network tool exits silently. No event.
2. The call is scanned for secret-shaped literals. Customs gates on specific token shapes only, never on a generic `KEY=value` assignment. None found: exit silently. No event.
3. Destination hosts are read from URLs, `user@host` arguments, written-out git remotes, and each network tool's own arguments. Hosts are lowercased and ports dropped.
   - After `curl` or `wget`, every word that is not an option or an option's value is a destination, whatever its shape: `evil.test.`, `1.2.3.4`, `localhost:9` and `[::1]` all count, and one that cannot be read asks. The value after an option that takes one is skipped, so `-o out.json` and `-H 'Authorization: …'` are not hosts. The value of a proxy option (`--proxy`, `-x`) is a host.
   - After `http`, `https` or `xh`, the URL is the first word that is not an option or a method. The request items after it are not hosts.
   - After `nc`, `ssh` or `sftp`, the first word that is not an option is the host, even when a URL appears elsewhere in the same command. What follows it is a port or a remote command. `ssh -J` names a host too.
   - After `scp` or `rsync`, each `host:path` word is remote. A colon after a slash is part of a local path.
   - An option customs does not know is skipped on its own, and its value is then read as a destination. That costs a prompt at most. Only options known to take a value have that value skipped, since skipping the wrong word would hide a host.
4. The whole call asks, as if no host were readable, when any of these holds. An allowed host elsewhere in the call cannot carry it through. This is the safe direction: it costs a prompt.
   - A candidate cannot be read as a host (`ev_il.test`, `[::1]`, over 253 characters).
   - A candidate is shaped like a secret (`https://<key>.evil.test/`). It is left out of the event and the reason.
   - One of the commands in the line runs a network tool but names no host customs can read (`nc "$HOST" 80`, `curl "$(cat url.txt)"`). The line is split on `;`, `|`, `&`, parentheses, backticks and newlines, quotes or not, so `sh -c 'curl …; nc …'` is split too.
   - A WebFetch URL holds a backslash, whitespace or a control character, which a URL parser reads differently from customs.
5. Each kind of secret is checked against each host. A call passes only when every gated kind is headed solely to hosts paired with that kind.
6. A pass emits `customs.egress.allowed` and writes nothing. A miss emits `customs.egress.flagged` and returns `ask`, or `deny` under `mode: "deny"`. The reason names the kind of secret and the host, never the value.

Customs never writes `allow`. It can add a prompt to a call another gate allowed, but it cannot loosen another gate's decision. When hooks disagree, Claude Code applies `deny` over `ask`, so a closed warden gate still wins.

### Built-in pairs

A host is trusted for its own kinds of secret only.

| Kind | Built-in hosts |
|------|----------------|
| `github_token` | `github.com`, `api.github.com`, `uploads.github.com` |
| `anthropic_key` | `api.anthropic.com` |
| `openai_key` | `api.openai.com` |
| `aws_access_key_id` | `*.amazonaws.com` |

A pattern matches a host exactly. A leading `*.` matches any subdomain and the bare domain too, so `*.amazonaws.com` accepts `amazonaws.com`.

`*.amazonaws.com` is broad on purpose. Any S3 bucket is a host under it, including one someone else owns, so an AWS access key id can reach any bucket without a prompt. That is accepted because the key id alone is low value: without its secret key it cannot sign a request.

`bearer_token` has no issuer and so no built-in pair. A bare bearer token is recorded, not gated: it emits `customs.egress.flagged` with `decision: "none"` and the call proceeds. A bearer whose value matches a specific kind, such as a GitHub token after the word `Bearer`, is checked as that kind.

## Destructive commands

Customs also asks before a destructive `git` or `rm` command that would lose work you cannot get back. It decides with context: which branch, whether anything would be lost, and where a path points. The same commands pass when nothing is at risk. There is no model call. A Bash command that mentions neither `rm` nor `git` is not read further.

Customs never writes `allow`. Like the secret gate, it only adds a prompt.

### `git push --force`

A push counts as forced with `-f`, `--force`, `--force-with-lease`, `--force-if-includes`, or a refspec starting with `+`.

| Condition | Reason |
|-----------|--------|
| The target is the repo's default branch | `default_branch` |
| The default branch cannot be read, and the target is `main`, `master` or `release/*` | `protected_branch` |
| The target cannot be told (`--all`, `--mirror`, or a detached HEAD with no refspec) | `unknown_target` |

A force push to any other branch passes. So does a push to `main` without force.

### `git reset --hard`

| Condition | Reason |
|-----------|--------|
| The tree has uncommitted changes to tracked files | `dirty_tree` |
| HEAD holds commits that are not in the target and not on any remote | `unpushed_commits` |
| The target is not a commit git can find | `unknown_target` |

A reset on a clean tree with nothing unpushed passes. A repository with no remotes has nothing to recover from, so a reset that moves HEAD back asks as `unpushed_commits`.

### `rm -rf`

It counts when the flags together include both recursive and force, in any spelling: `-rf`, `-fr`, `-Rf`, `-r -f`, `--recursive --force`. Each target is checked, and the first one that trips a rule names the reason.

| Condition | Reason |
|-----------|--------|
| The target holds `$`, a backtick, or starts with `~`, or is a brace list (`{a,b}`, `{a..c}`), even inside the project | `unexpanded` |
| The target is relative and customs cannot tell the directory it runs from (after `cd "$X"`) | `unknown_target` |
| The target resolves to `/` or to your home folder | `home_or_root` |
| The target resolves outside the project folder | `outside_project` |
| The target is the project folder itself, or a glob that covers all of it (`*`, `.*`, `./*`) | `project_root` |
| The target is `.git` or inside it | `git_dir` |

`rm -rf node_modules dist` inside the project passes.

The project folder is `$CLAUDE_PROJECT_DIR` when set, else the top of the repository from the hook's working directory, else that directory. A `cd` earlier in the line changes how a relative target resolves, not where the project is, so `cd / && rm -rf tmp` asks as `outside_project`. Paths are compared as text: `.`, `..` and repeated `/` are collapsed.

### How the command is read

The line is split into separate commands on unquoted `;`, `&&`, `||`, `|`, `&` and newlines, and each is judged on its own, so `ls -r; grep -f pats file` does not read as `rm -rf`. Customs skips leading `VAR=value` assignments and the wrappers `sudo`, `command`, `builtin`, `exec`, `nohup`, `time` and `env`, and strips a leading backslash or directory (`\rm`, `/bin/rm`).

- The string given to `bash -c`, `sh -c`, `zsh -c` and `eval` is read, one level deep, along with the contents of `$( )`, backticks and `( )`. A deeper nested string that still mentions `rm`, `push` or `reset` asks as `unknown_target`.
- A heredoc body is text, so a commit message that mentions `rm -rf /` does not prompt. The `$( )` and backticks in an unquoted heredoc (`<<EOF`) are still read, since the shell runs them. A quoted delimiter (`<<'EOF'`) makes the body plain text. A heredoc fed to `bash`, `sh` or `zsh` is read as a script.
- A literal `cd` or `pushd` changes the directory later commands are judged from. After `cd "$X"` the directory is unknown, so a relative `rm -rf` target and any git command after it ask as `unknown_target`. A `cd` inside `( )`, `$( )`, backticks, `<( )` or a `bash -c` string stays there, as it does in the shell; one inside `{ }` or `eval` carries on.
- A literal `git checkout <branch>` or `git switch <branch>` earlier in the line, in the same repository, sets the branch a later `git push --force` or `git reset --hard` is judged on, and `-b`, `-B`, `-c` and `-C` judge the new branch from its start point. A checkout customs can't follow (`git checkout "$B"`, `-`, `--detach`, a tag or commit) makes a later push or reset ask as `unknown_target`. `git checkout -- <paths>` restores files and changes nothing.
- `git -C <dir>` sets the repository that one git command is judged in.
- When customs cannot read the context it needs, it asks. When unsure, ask. If customs itself fails, it fails open and emits `customs.check.failed` with `stage: "destructive"`. `git push` or `git reset` outside any repository passes.

### Configuration

```json
{
  "customs": {
    "destructive": {
      "enabled": true,
      "mode": "ask"
    }
  }
}
```

| Key | Default | Description |
|-----|---------|-------------|
| `destructive.enabled` | `true` | Set `false` to turn the destructive gate off. The secret gate is unaffected. |
| `destructive.mode` | `"ask"` | `ask` prompts you. `deny` blocks the call. Any other value is treated as `ask` and emits `customs.check.failed` with `stage: "config"`. |

The two gates have separate keys: `mode` governs the secret gate and `destructive.mode` governs this one.

### What the destructive gate does not catch

- **Symlinks.** Paths are compared as text and symlinks are not resolved, so a link inside the project that points outside it is not caught.
- **`xargs rm -rf` and `find … -exec rm -rf`.** Their targets come from a pipe or from `{}`, so they cannot be judged. `echo ~ | xargs rm -rf` gets through.
- **Other wrappers.** Customs sees through `sudo`, `command`, `builtin`, `exec`, `nohup`, `time` and `env`, and no others. `nice rm -rf ~` and `timeout 5 rm -rf ~` are not seen.
- **A `cd` in a pipeline or a background job.** The shell runs each element of a pipeline, and a command ended by `&`, in a shell of its own, so a `cd` there doesn't reach later commands. Customs still follows it, so it can shift where a later target is judged from. `cd src | true; rm -rf ../x` is judged as `src/../x`, inside the project, while the shell deletes `../x`.
- **Other destructive commands (not in v1).** `git clean -f`, `git branch -D`, `git checkout -- .`, `git restore .`, `git push --delete`, `find -delete`, and `rm` without both recursive and force. Migrations and other commands against a production database are planned next, through a config list of production hosts or environments.

## Activation

Install Customs from the marketplace:

```
/plugin install customs@onlooker-community
```

Then enable it in `.claude/settings.json`. Customs is opt-in and does nothing until you do.

```json
{
  "enabledPlugins": {
    "customs@onlooker-community": true
  }
}
```

## Configuration

All keys are optional. Unset keys fall back to the plugin's `config.json` defaults, and a `customs` key in `.claude/settings.json` is merged over them.

```json
{
  "customs": {
    "mode": "ask",
    "pairs": {},
    "record_only_kinds": ["bearer_token"]
  }
}
```

| Key | Default | Description |
|-----|---------|-------------|
| `mode` | `"ask"` | `ask` prompts you to approve the call. `deny` blocks it outright. Any other value is treated as `ask` and emits `customs.check.failed` with `stage: "config"`. |
| `pairs` | `{}` | Extra hosts per kind of secret. These **add** to the built-in pairs. |
| `record_only_kinds` | `["bearer_token"]` | Kinds that are recorded with `decision: "none"` and never gated. |

To allow a self-hosted GitHub for GitHub tokens:

```json
{
  "customs": {
    "pairs": {
      "github_token": ["ghe.example.com"]
    }
  }
}
```

User pairs add to the built-ins rather than replacing them. The built-in pairs live in code (`scripts/lib/customs-allowlist.sh`), not in `config.json`, because the config loader's deep merge replaces arrays: with the built-ins in config, one user pair would silently drop `github.com`. Replacing the built-ins is deliberately not offered.

## What it does not catch

- **Secrets referenced through variables** (`$GITHUB_TOKEN`, `op run`). The command text never holds the value, and expanding variables would mean reading the environment.
- **Indirect egress.** A script the command runs that sends the secret later. Customs sees the call it is given, not what that call does next.
- **Request bodies read from files** (`curl -d @file`). Customs does not read files.
- **Package installs** (typosquat-shaped names, unpinned versions). Tracked as ONL-204.
- **Hosts hidden in variables or built at runtime.** These are not caught as such, but they ask, since an unreadable host is never a pass.
- **Clients outside the tool list.** `python`, `node`, `perl`, `ruby`, `socat`, `telnet`, `openssl s_client` and cloud CLIs such as `aws` or `gcloud` are not network tools to customs, so a secret they send passes unchecked.
- **Command text crafted to evade it.** Neither check assumes the command was written to fool it. Quote concatenation (`api.github.com"".evil.test`), curl's `--connect-to` and `--resolve`, and `GH_HOST=` all send a call somewhere other than the host customs reads. Quote splitting (`r''m`) and brace expansion (`{rm,-rf,/}`) slip past the destructive gate.

## Unattended runs

When no one can answer an `ask`, Claude Code denies the call and the model reads the reason in the tool result. Measured 2026-10-25 with Claude Code 2.1.308: the live ask canary in `test/bats/gate-block-contract.bats` passes, so a `-p` run denies an `ask` that nobody answers. `ask` also holds in auto mode: the classifier can still deny the call, but it cannot approve it silently.

Run the canary with `ONLOOKER_GATE_E2E=1`. On a machine where `claude` is an account-picker shell function rather than a binary, put a shim first on `PATH` that sets `CLAUDE_CONFIG_DIR` and calls the real binary; the design plan has the exact shim.

## Failure behavior

Customs fails open, the reverse of the shared secret-pattern lib. A gate on every Bash call that failed closed would turn a missing `python3` into a session where no shell command runs, and the likely response is to disable customs. So any internal error exits 0 with no output, and emits `customs.check.failed` with the `stage` that failed: `input`, `detect`, `destination`, `config`, or `destructive`. A broken customs shows up as a failure on the Sessions page, never as quiet.

## Events emitted

Customs emits `customs.*` events from [`@onlooker-community/schema`](https://github.com/onlooker-community/schema) to `~/.onlooker/logs/onlooker-events.jsonl`.

| Event | When | Key payload fields |
|-------|------|--------------------|
| `customs.egress.flagged` | A gated kind is headed somewhere unpaired, or a record-only kind is present. | `tool`, `kinds`, `hosts`, `decision` (`ask`, `deny`, or `none`) |
| `customs.egress.allowed` | Every gated kind is headed only to hosts paired with it. | `tool`, `kinds`, `hosts` |
| `customs.destructive.flagged` | The destructive gate asked or denied. One per call, naming the first reason in the line. | `action` (`force_push`, `reset_hard`, `rm_rf`), `reason`, `decision` (`ask` or `deny`) |
| `customs.destructive.passed` | The line held a destructive command and nothing in it asked. | `action` |
| `customs.check.failed` | Customs could not complete the check and failed open. | `tool`, `stage` |

Payloads carry the kind of secret and the host, never the secret, the command, or a URL path. Destructive events carry the action and the reason, never a path, a branch name or the command. An event about a leak must not be the leak. The `hosts` list holds at most the first 16 hosts; every host is still decided. No event is emitted for a call with no network tool, or with one but no secret. Claude Code records no event for your answer to a prompt, so Customs cannot count approvals.

## Requirements

- The `ecosystem` plugin installed (for the `~/.onlooker/` substrate and canonical event emission).
- `jq` for JSON manipulation.
- `python3` for secret detection. Without it Customs fails open with `stage: "detect"`.
- `node` for canonical-event emission.
