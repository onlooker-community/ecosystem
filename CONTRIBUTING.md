# Contributing

Thanks for helping. This repository is a Claude Code plugin marketplace: the `ecosystem` substrate at the root and seventeen plugins under `plugins/`. [docs/architecture.md](./docs/architecture.md) explains how they fit together, and [docs/adr/](./docs/adr/) records why they're built the way they are.

Found a vulnerability? Don't open an issue. Follow [SECURITY.md](./SECURITY.md).

## Setup

Install tools with [mise](https://mise.jdx.dev/), then the Node dependencies:

```bash
mise install
npm ci
```

## Tests

```bash
npm test               # bats + node suite
npm run test:ci        # everything CI runs: shellcheck, bats, node, lints
```

Tests use an isolated temp home, so nothing writes to your real `~/.onlooker/`. Run the node suite through `npm run test:schema` rather than a bare `node --test`, and bats through `npm run test:bats` rather than bare `bats`: the npm scripts set `ONLOOKER_VALIDATE=1`, and tests that expect a schema rejection pass vacuously without it.

## Conventions

- Hooks are bash scripts. They can shell out to `node`, but there are no Python or Node hook entry points.
- Emit events only through `scripts/lib/onlooker-event.mjs`. Event types follow `<plugin>.<noun>.<verb>` (for example `tribunal.gate.blocked`) and must be registered in [`@onlooker-community/schema`](https://github.com/onlooker-community/onlooker/tree/main/packages/schema) before a plugin emits them. It lives at `packages/schema` in the onlooker monorepo.
- Store runtime files under `${ONLOOKER_DIR:-$HOME/.onlooker}/<plugin>/<project-key>/`. Never hardcode `~/.onlooker`.
- Shared helpers in `scripts/lib/` are vendored into each plugin. Edit the canonical copy, then run `scripts/sync-shared-libs.sh`.
- Use American English in code, comments, docs, and commit messages.

[CLAUDE.md](./CLAUDE.md) has the full set of rules, with the history behind each one. It's written for coding agents, but it's the most complete reference for people too.

## Adding a plugin

1. Create `plugins/<name>/` with `.claude-plugin/plugin.json`, `config.json`, and `hooks/hooks.json`.
2. Register its event types in `@onlooker-community/schema`, and triage each one into `test/bus-coverage.json`.
3. Store artifacts under `${ONLOOKER_DIR:-$HOME/.onlooker}/<name>/<project-key>/`, deriving the key with the vendored `onlooker-project-key.sh`.
4. Register the plugin in `.claude-plugin/marketplace.json`, `release-please-config.json`, and `.release-please-manifest.json`. Its marketplace entry needs a `category` matching its README section: `substrate`, `memory`, `quality`, `safety`, `cost`, or `observability`.
5. Fail soft when `$ONLOOKER_DIR` is missing. A plugin must never block a session it wasn't invited into.

## Commits and pull requests

- Open a pull request for every change. Nothing is pushed straight to `main`.
- Commit messages and PR titles follow [Conventional Commits](https://www.conventionalcommits.org). Pull requests are squash-merged, so the PR title becomes the commit that [release-please](https://github.com/googleapis/release-please) reads.
- Each plugin is released on its own, and a `feat` or `fix` touching a plugin's directory releases it. Keep a pull request to one plugin where you can. Cross-plugin doc or comment edits belong in a separate `docs:` PR so they don't cut a release of every plugin they touch.
- CI must pass before merge.
