## Why

<!-- The problem or motivation, in one to three sentences. -->

## What

<!-- The approach. Brief, not a code walkthrough. -->

## Notes for reviewers

<!-- Non-obvious decisions, open questions, or "looks wrong but isn't". Note release impact if this touches more than one plugin. -->

## Checklist

- [ ] `npm run test:ci` passes locally, or I've said here which parts I didn't run
- [ ] New event types are registered in `@onlooker-community/schema` and triaged in `test/bus-coverage.json`
- [ ] The title is a Conventional Commit (it becomes the squash commit release-please reads)
