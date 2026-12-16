# Customs: destructive-action gate

*Design, 2026-12-15, approved the same day. ONL-365. Builds on [the outbound gate's design](2026-10-25-customs-outbound-gate-design.md).*

## Why

Nothing in the ecosystem stops a destructive command. Compass judges whether intent is clear, warden checks incoming content, and customs checks secrets leaving the machine. `git push --force` to `main`, `git reset --hard` over uncommitted work, and `rm -rf` outside the project all run unchallenged. The [plugin gap analysis](https://linear.app/onlooker/document/plugin-gap-analysis-b5bc2241002e) ranks this first.

Claude Code's own `permissions.deny` can block a command by its text, but it can't tell a force-push to your feature branch from one to `main`. This gate earns its place by deciding with context: which branch, whether anything would be lost, and where a path points.

## Goals

* Ask (or deny, if configured) before a destructive git or `rm -rf` command that would lose work you can't get back.
* Let the same commands through when nothing is at risk: a force-push to your own branch, a reset on a clean tree with nothing unpushed, `rm -rf node_modules`.
* Say exactly why, in one line, when it asks.
* Cost nothing measurable on Bash calls that don't mention `rm` or `git`.

## Non-goals (v1)

* Migrations or other commands against a production database. Planned next, through a config list naming production hosts or environments.
* `git clean -f`, `git branch -D`, `git checkout -- .`, `git restore .`, `git push --delete` or `:branch`, `find -delete`, and `rm` without both recursive and force.
* `xargs rm -rf` and `find … -exec rm -rf {} +`. Their targets come from a pipe or from `{}`, so they can't be judged, and catching them would mean asking on common in-project cleanup like `find . -name node_modules -prune -exec rm -rf {} +`. Meagan chose to leave them out of v1, so `echo ~ | xargs rm -rf` gets through. This is a known gap, stated in the README.
* Resolving symlinks. Paths are compared lexically, so a symlink inside the project that points outside it is not caught. This is a known gap, stated in the README.

## Anti-goals

* A prompt on ordinary in-project cleanup. If `rm -rf dist` asks, people turn customs off, and they lose the secret gate with it.
* Any model call. Every decision is a pattern match plus, on a hit, a few `git` reads.
* Writing `allow`. Like the rest of customs, the gate only ever adds a prompt. It can never loosen another gate's decision.
* Logging what the command touched. Events carry the action and the reason, never paths, branch names or the command text.

## Approaches

1. **A new library, `customs-destructive.sh`, called from the existing hook before the network early-exit.** A bash `[[ =~ ]]` prefilter catches anything shaped like `rm` or `git`. Only on a hit does the library split the line into separate commands, read each one's arguments, and call `git` for context. No new process, and near-zero cost on ordinary calls. **Chosen.**
2. **A second hook script in customs on the same Bash matcher.** It keeps the code separate, but starts another process on every Bash call: about 50ms of shared-lib setup each time (ONL-292). That defeats the reason for putting the gate in customs.
3. **Parse with python's `shlex`,** since customs already uses python3 for secret detection. Its quote handling is exact, but it starts python on every Bash call. Today a call with no network tool never does.

Meagan chose to put the gate in customs' existing `PreToolUse` Bash hook rather than ship a new plugin, and handed the rest of the how to the builder. Approach 1 was the builder's pick.

## Behavior

### Where it runs

In `customs-pre-tool-use.sh`, for `Bash` only, right after the command is read and **before** the `customs_has_network_tool` early exit. It runs when `customs.destructive.enabled` is true (the default). The secret check below it is unchanged.

### Reading the command line

1. **Prefilter.** One `[[ =~ ]]` match on the whole text for `rm` or `git` as a word. No match means the library returns at once: no subprocess, no `jq`, no `git`.
2. **Split into simple commands** on unquoted `;`, `&&`, `||`, `|`, `&` and newlines. Single quotes, double quotes and backslash escapes are respected. ONL-362 is what happens otherwise: compass's classifier let one pattern run across `;` and read `grep -i` as `sed -i`.
3. **Look inside code passed as a string.** The quoted argument of `bash -c`, `sh -c`, `zsh -c` and `eval` is split and checked the same way, one level deep. The contents of `$( … )`, backticks and `( … )` subshells are checked too.
4. **Find the command word.** Skip leading `VAR=value` assignments, and the wrappers `sudo` (with its options), `command`, `builtin`, `exec`, `nohup`, `time` and `env` (with its options and assignments). Strip a leading backslash (`\rm`) and any directory prefix (`/bin/rm`, `./rm`).
5. **Track the directory.** A literal `cd <dir>` or `pushd <dir>` earlier in the same line changes the directory later commands are judged from. A `cd` to a non-literal target (`cd "$X"`) makes the directory unknown: any relative `rm -rf` target judged after it, and any git command after it, asks with `unknown_target`. *(Builder's call, from the review.)*
7. **Heredoc bodies are text, not commands**, unless the heredoc feeds `bash`, `sh` or `zsh` (`bash <<'EOF'`), in which case the body is checked like a `-c` string. A commit message or note that mentions `rm -rf /` doesn't prompt, and this repo's own `bash <<'ONLOOKER_SKILL'` skill blocks are still checked. *(Builder's call, from the review.)*
6. **`git -C <dir>`** sets the repository that one git command is judged in.

### `git push --force`

It counts as forced when it has `-f`, `--force`, `--force-with-lease` (with or without a value), `--force-if-includes`, or any refspec starting with `+`.

**Target branch:**
* `src:dst` or `+src:dst` targets `dst`. A bare `src` targets `src`. `HEAD` means the current branch. `refs/heads/` is stripped.
* With no refspec, the target is the current branch's upstream branch name if one is set, otherwise the current branch.
* `--all`, `--branches` or `--mirror`, or a detached HEAD with no refspec, has an **unknown** target.

**Default branch:** `git symbolic-ref --short refs/remotes/<remote>/HEAD`, with the remote prefix stripped. `<remote>` is the remote written in the command, or else the current branch's upstream remote, or else `origin`.

**Decision:**

| Condition | Result | Reason |
| -- | -- | -- |
| Target is the default branch | ask | `default_branch` |
| Default can't be read, and target is `main`, `master` or `release/*` | ask | `protected_branch` |
| Target unknown | ask | `unknown_target` |
| Otherwise | pass | |

### `git reset --hard`

**Target:** the first non-option argument, or `HEAD`. If `git rev-parse --verify <target>^{commit}` fails, the target is **unknown**.

| Condition | Result | Reason |
| -- | -- | -- |
| `git status --porcelain --untracked-files=no` is non-empty | ask | `dirty_tree` |
| `git rev-list -n1 HEAD --not <target> --remotes` prints a commit: HEAD has commits that aren't in the target and aren't on any remote | ask | `unpushed_commits` |
| Target unknown | ask | `unknown_target` |
| Otherwise | pass | |

A repository with no remotes has nothing to recover from, so any reset that moves HEAD back asks under `unpushed_commits`. That's intended.

### `rm -rf`

It counts when the flags together include both recursive (`-r`, `-R`, `--recursive`) and force (`-f`, `--force`), whether combined or separate: `-rf`, `-fr`, `-Rf`, `-r -f`, `--recursive --force`. `--` ends the options. With no target, it passes.

**Project folder:** fixed for the session, never taken from wherever an earlier `cd` left the shell. It's `$CLAUDE_PROJECT_DIR` when set, otherwise `git rev-parse --show-toplevel` from the hook's `cwd`, otherwise that `cwd`. A `cd` in the line, or in an earlier call, only changes how relative targets resolve. So `cd / && rm -rf tmp` and `cd ~ && rm -rf Documents` both ask with `outside_project`. *(Builder's call, from the review.)* Paths are normalized lexically, collapsing `.`, `..` and repeated `/`. Symlinks aren't resolved.

**Each target** asks when any of these is true. The first that applies names the reason:

| Condition | Reason |
| -- | -- |
| Contains `$`, a backtick, or starts with `~` | `unexpanded` |
| Relative, and the directory it's judged from is unknown (after `cd "$X"`) | `unknown_target` |
| Resolves to `/` or to `$HOME` | `home_or_root` |
| Resolves outside the project folder | `outside_project` |
| Resolves to the project folder itself, or is a glob covering all of it (`*`, `.*`, `./*` at its top level) | `project_root` |
| Is `.git` or inside it | `git_dir` |

If no target trips a condition, it passes.

### When it asks

* **Mode:** `customs.destructive.mode` is `ask` (default) or `deny`. Any other value asks, and emits `customs.check.failed` with stage `config`, the same as the secret check.
* **Reason text:** one line naming the command and what it would do, for example: "customs: `git push --force` rewrites `main`, the repo's default branch" or "customs: `rm -rf` reaches outside the project folder". Paths and branch names may appear in the prompt, which only the user sees, but never in events.
* **Several commands in one line:** if more than one would ask, the first in the line names the reason.
* **Both checks firing:** if the secret check also flags the same call, the hook returns a single decision. `deny` wins over `ask`, and both reasons are shown.

### Failure handling

* Reading context fails (`git` errors while inside a repository, or a target can't be resolved): **ask**, with the reason for that action (`unknown_target`, `unexpanded` and so on). When unsure, ask.
* An internal failure (`jq` missing, a library error): **fail open**, the same as the rest of customs, and emit `customs.check.failed` with a new stage, `destructive`.
* `git push` or `git reset` outside any repository: pass. git itself will fail.

## Events

Registered in `@onlooker-community/schema` first, in a schema PR that releases before the ecosystem change. The ecosystem's schema dependency is then bumped, and both types are triaged in `test/bus-coverage.json`.

| Type | Role | Payload |
| -- | -- | -- |
| `customs.destructive.flagged` | output | `action` (`force_push`, `reset_hard`, `rm_rf`), `reason` (`default_branch`, `protected_branch`, `unknown_target`, `dirty_tree`, `unpushed_commits`, `unexpanded`, `home_or_root`, `outside_project`, `project_root`, `git_dir`), `decision` (`ask`, `deny`) |
| `customs.destructive.passed` | skipped | `action` |
| `customs.check.failed` | failed | The existing `stage` enum gains `destructive` |

**One event per tool call.** `flagged` when the call asks, naming the first reason in the line. `passed` when the line held at least one destructive command and nothing in it asked; its `action` is the first destructive command's. A call with no destructive command emits neither. When the secret check also fires, each check's event records its own decision: `customs.egress.flagged`'s `decision` is the secret check's mode, even if the destructive check's `deny` decided the call. *(Builder's call, from the review.)*

`passed` is there so a later calibrator (ONL-158) can see how often the gate saw a destructive command and let it through. Without it, block rates have no denominator. Neither payload carries paths, branch names or the command.

## Config

```json
"customs": {
  "destructive": {
    "enabled": true,
    "mode": "ask"
  }
}
```

Both keys are read through `customs-config.sh`, like the existing ones. Overrides go under the `customs` key in user or project settings (ADR-004).

## Documentation

* **Customs' README and `plugin.json` description** change from "outbound secret gate" to cover both checks. The README gains a section giving the rules above, the known symlink gap, and how to turn the gate off or switch it to `deny`.
* **`docs/data-and-cost.md`:** no change. The gate makes no model call and sends nothing anywhere.

## Testing

* **Each decision row above**, as bats tests driving the real hook with built input. Git cases run against fixture repositories set up in the test: a default branch and a feature branch, a bare remote, dirty and clean trees, unpushed commits. They don't depend on the checkout the tests run from: CI checks a PR out at a detached HEAD (the ONL-363 test fix).
* **Reading the command line:** `sudo rm -rf /`, `\rm -rf ~`, `/bin/rm -rf /`, `bash -c 'rm -rf ~'`, `cd / && rm -rf tmp`, `git -C ../other push -f origin main`, `echo hi; rm -rf ../x`. Also the ONL-362 shape run in reverse, so separators can't join two commands into one match: `ls -r; grep -f pats file` must not read as `rm -rf`.
* **Passing cases**, which matter as much as the asking ones: `rm -rf node_modules dist`, a force-push to a feature branch, a reset on a clean tree with nothing unpushed, `git push origin main` without force, and `grep -rf`.
* **Cost:** a `PATH` stub that records calls shows an ordinary Bash call (`ls -la`) starts no `git` and no `jq` beyond what the hook already starts.
* **Events:** each event type is driven by at least one test, and payloads hold only enum values. Checked with a fixture path holding a marker string, which must not appear in the event log.
* **Combined decisions:** a command that both force-pushes `main` and sends a secret to a foreign host gives one decision, with `deny` winning when either mode is `deny`.

## Left to the builder

* How to split the line. Whatever passes the tests above. The ONL-362 lesson is the constraint: patterns apply per simple command, never across a separator.
* The exact wording of the reason text, within the shape above.
* The order of the git reads, provided none of them runs before the prefilter matches.
