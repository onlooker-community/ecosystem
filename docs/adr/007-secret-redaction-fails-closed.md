# ADR-007: Secret Redaction in the Emitter Fails Closed

**Status:** Accepted  
**Date:** 2026-12-13  
**Amends:** [ADR-005](005-runtime-emitter-fails-open.md)

## Context

The shared event log stored every Bash command, WebFetch URL and prompt excerpt exactly as typed (ONL-348). A token pasted into `curl -H "Authorization: Bearer …"` sat in plain text under `~/.onlooker/logs/` and `session-history/`, indefinitely. Lineage and historian already redacted what they stored; the substrate every plugin writes through did not.

`buildCanonicalEvent` now runs each payload through `scripts/lib/onlooker-redact.mjs`, which reads its patterns from `scripts/lib/onlooker-secret-patterns.json`, the same table the python lib in lineage, historian and customs reads. That puts a file read on the emit path, so the emitter can now fail in a way it could not before: the table can be missing or malformed.

ADR-005 settled how the emitter treats its own failures: **fail open**. A validator that could not load used to drop every event, and one machine went 18 days with an empty log. "A telemetry pipeline that deletes everything when a dependency is missing is worse than one that records a slightly-off event."

Applied here, fail-open would mean: no table, so write the payload unredacted.

## Decision

**When the pattern table cannot be loaded, the emitter writes no event.** `loadSecretPatterns` throws, `buildCanonicalEvent` calls it before taking a machine id or a sequence number, and each emit command's existing error path exits non-zero with the reason on stderr.

ADR-005 still governs every other emitter failure. The line between them is whether the failure can be repaired after the fact:

- A slightly-off envelope (schema drift) is recoverable. The event can be read, reported, and corrected later. Dropping it loses information for no gain.
- An unredacted secret is not recoverable. Once it is on disk it has been in every backup, sync and copy of that file since. The scrub (`scripts/onlooker-scrub-secrets.mjs`) can remove it from the log, not from wherever the log went.

So the cost of fail-open here is a leak, and the cost of fail-closed is lost telemetry. This ADR picks lost telemetry.

## Consequences

- **The drop is silent at runtime.** Hooks treat empty emitter output as a skip and exit 0 (see [architecture.md](../architecture.md), "The event bus"), so the stderr line goes nowhere a person reads. This is the same silence ADR-005 describes. It is acceptable only because the failure should never reach a user:
  - The table is a committed file beside the emitter in the ecosystem plugin. It ships in the same clone, so there is no install step that can miss it, unlike the `node_modules` dependency ADR-005 removed.
  - `test/node/onlooker-redact.test.mjs` fails the build if the table or the redaction module is not beside the emitter.
  - Plugins that vendor the python lib carry their own copy of the table; `test/bats/shared-lib-vendoring.bats` requires the JSON wherever the lib is vendored.
- **Hook-health still sees the run.** A dropped event does not make a hook disappear from `hook-health.jsonl`, so a plugin whose events stop while its hook keeps running is visible there. That is the signature to look for if this ever fires.
- **The emitter imports a sibling module.** That is still zero external dependencies in ADR-005's sense: `onlooker-redact.mjs` uses only `node:` stdlib and ships beside `onlooker-event.mjs`.
- **What counts as a secret is the pattern table, nothing more.** Values are matched; object keys are not consulted. An opaque value whose only clue is the key it sits under (an `api_key` field holding a random string) is written as-is. Widening that is a change to the table and its consumers, not to this decision.
