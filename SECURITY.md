# Security policy

Onlooker plugins run as Claude Code hooks with your user's permissions. Several of them read session transcripts or tool output (historian, lineage, archivist, scribe, warden), and some decide whether a tool call goes ahead (warden, customs, compass, governor). A flaw in one of them can leak what you worked on, or let through something a gate was meant to stop. Please report it privately.

## Reporting a vulnerability

Use GitHub's private reporting form: [Report a vulnerability](https://github.com/onlooker-community/ecosystem/security/advisories/new).

Please don't open a public issue, pull request, or discussion for a vulnerability.

A useful report includes:

- the plugin and version (from its `.claude-plugin/plugin.json`, or `/plugin`)
- what an attacker controls: a fetched page, a file in the repo, a prompt, a config value
- the steps or input that reproduce it, and what happens as a result
- your Claude Code version and OS

We'll acknowledge the report, keep you updated while we work on a fix, and credit you in the advisory unless you'd rather we didn't.

## Supported versions

Each plugin is versioned and released on its own. Fixes land in the latest release of the affected plugin; older releases are not patched. Update through `/plugin` to pick them up.

## In scope

- Content that reaches a plugin's hooks (a web page, a file, a transcript) and makes the hook run commands, write files, or emit data it shouldn't.
- A gate (warden, customs, compass, governor, inspector) that can be bypassed by crafted input, as opposed to by its documented override.
- Secrets, transcript content, or file contents written somewhere other than the plugin's documented storage under `$ONLOOKER_DIR` (default `~/.onlooker/`), or sent off the machine.
- Redaction in lineage, historian, or customs that misses the kind of secret it claims to catch.

## Out of scope

- A gate doing what its README says it does, including false positives and the user-facing override (for example `/warden clear` or `compass: proceed`). File those as ordinary bugs.
- Anything that requires an attacker to already be able to run code as your user or edit your Claude Code settings.
- Behavior of Claude Code itself or of the model. Report those to Anthropic.
