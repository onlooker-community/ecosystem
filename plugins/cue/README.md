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
  removed first, then the command is split on `&&`, `||`, `;`, `|` and
  newlines, so `echo "pnpm generate:migrations"` does not match.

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

Use `onlooker trigger add` (see `onlooker trigger add --help` for its
arguments). A trigger is a kind, `file` or `command`, and a regular
expression. Start a new session afterward: triggers are read when the session
is armed.

## Known limits

- The lesson is shown **after** the tool runs, not before. cue cannot stop the
  edit it comments on.
- A lesson is **not shown again after a compaction**. The once-per-session
  record survives, but the context that held the note does not.
- A session with no `onlooker` CLI on `PATH` is not armed, and cue shows
  nothing. The failure is recorded in hook-health.
