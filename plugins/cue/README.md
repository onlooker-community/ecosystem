# cue

Shows a lesson to the agent at the moment one of its triggers matches what the
agent just did.

## What cue shows, and when

At SessionStart, cue asks the `onlooker` CLI for the armed playbook
(`onlooker playbook --json --armed`) and stores it for the session under
`$ONLOOKER_DIR/cue/<session_id>/armed.json`.

After each `Edit`, `Write`, `MultiEdit`, `NotebookEdit` or `Bash` call, a
PostToolUse hook checks the call against that file:

- A **file trigger** matches the edited file's path, resolved with `realpath`
  and made relative to the repository root. A file outside the repository, or a
  path containing a newline, never matches.
- A **command trigger** matches a segment of the command. Quoted text is
  removed first, heredoc bodies and comments are dropped, then the command is
  split on `&&`, `||`, `;`, `|` and newlines, so
  `echo "pnpm generate:migrations"` does not match.

The matcher is the same one onlooker runs in JavaScript. The shared vectors in
`vectors/trigger-match.json` pin both.

The lesson's claim goes back to the agent as additional context:

```text
A lesson from your pool applies to what you just did (lesson <id>; trigger: your edit to <path>):
<claim>
```

For a command the parenthesis reads `trigger: a command you just ran`. The note
carries context only. It never allows, asks or denies anything.

## Limits

- At most **2 lessons** are shown per tool call. A third matching lesson waits
  for the next match.
- Each lesson is shown **once per session**. The hook claims it by creating
  `<session>/shown/<lesson_id>`, so a lesson already claimed is skipped.

## The event

Each showing records one `cue.lesson.shown` event:

| Field              | Holds                           |
| ------------------ | ------------------------------- |
| `lesson_id`        | the lesson shown                |
| `trigger_id`       | the trigger that matched        |
| `trigger_revision` | that trigger's revision         |
| `tool`             | the tool name, for example Bash |

It leaves out the file path, the command and the claim text. The log says which
lesson was shown, not what the agent was doing.

## Adding a trigger

You write a glob or command words, never a regular expression. The CLI
compiles your pattern into the regex cue matches with.

```sh
onlooker trigger add <lesson-id> --file '**/schema.ts'
onlooker trigger add <lesson-id> --command pnpm generate:migrations
```

Manage them with `onlooker trigger list [lesson-id]`,
`onlooker trigger edit <trigger-id> <pattern>` and
`onlooker trigger retire <trigger-id>`.

- **Onlooker CLI 2.24.0 is the minimum.** An older CLI has no `--armed`, so cue
  cannot arm a session with it.
- A file trigger matches only in the repository the session started in.
- `onlooker sync` brings triggers written on other machines.
- Start a new session after changing triggers: they are read when the session
  is armed.

## Known limits

- The lesson is shown **after** the tool runs, not before. cue cannot stop the
  edit it comments on.
- A lesson is **not shown again after a compaction**. The once-per-session
  record survives, but the context that held the note does not.
- A subagent's matching tool call can take the once-per-session showing, and
  the lesson then goes to the subagent's context, not the main agent's.
- Heredoc bodies and comments never match, and a command that follows a
  heredoc in the same Bash call is missed.
- ANSI-C `$'…'` quoting is not handled.
- Only the first 16 KB of a command is matched.
- A session with no `onlooker` CLI on `PATH` is not armed, and cue shows
  nothing. The failure is recorded in hook-health.
