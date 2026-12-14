# cue

Shows a lesson to the agent when one of its triggers matches what the agent just did.

At SessionStart, cue asks the `onlooker` CLI for the armed playbook
(`onlooker playbook --json --armed`) and stores it for the session under
`$ONLOOKER_DIR/cue/<session_id>/armed.json`. A later PostToolUse hook reads it.

This is a stub. The matching hook and full documentation arrive with the
rest of ONL-353.
