# Changelog

## [0.98.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.97.0...ecosystem-v0.98.0) (2026-12-24)


### Features

* **echo:** record measurement calls in the event log :abacus: ([#722](https://github.com/onlooker-community/ecosystem/issues/722)) ([4aee488](https://github.com/onlooker-community/ecosystem/commit/4aee488ebcce1cfc89849eb22af4607303bd4f5c))

## [0.97.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.96.0...ecosystem-v0.97.0) (2026-12-23)


### Features

* **lineage:** measure whether the agent's added lines survive :seedling: ([#720](https://github.com/onlooker-community/ecosystem/issues/720)) ([1b9f75c](https://github.com/onlooker-community/ecosystem/commit/1b9f75c1c75c6aab41c6230b0b0fc2ec8ce93928))

## [0.96.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.95.0...ecosystem-v0.96.0) (2026-12-22)


### Features

* **cue:** count the calls after a lesson is shown :eyes: ([#718](https://github.com/onlooker-community/ecosystem/issues/718)) ([5b944fe](https://github.com/onlooker-community/ecosystem/commit/5b944fe7ea3dee9db79898abf065ea0ba8d6b535))

## [0.95.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.94.0...ecosystem-v0.95.0) (2026-12-21)


### Features

* record permission prompts, denials and interrupts :traffic_light: ([#716](https://github.com/onlooker-community/ecosystem/issues/716)) ([2eda5a4](https://github.com/onlooker-community/ecosystem/commit/2eda5a4e2f2685a4b531e6716b2e6373045e1511))

## [0.94.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.93.1...ecosystem-v0.94.0) (2026-12-20)


### Features

* classify a shell command line as test, lint, typecheck or build :mag: ([#712](https://github.com/onlooker-community/ecosystem/issues/712)) ([43ad0e3](https://github.com/onlooker-community/ecosystem/commit/43ad0e321d213a0892460588880a17e6bf12b2d1))
* record what kind of command each Bash call ran :label: ([#714](https://github.com/onlooker-community/ecosystem/issues/714)) ([37598c8](https://github.com/onlooker-community/ecosystem/commit/37598c85d26b123207036036e64f1ba741b77379))

## [0.93.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.93.0...ecosystem-v0.93.1) (2026-12-18)


### Bug Fixes

* give every concurrent first emitter the same machine id :handshake: ([#708](https://github.com/onlooker-community/ecosystem/issues/708)) ([eab3b29](https://github.com/onlooker-community/ecosystem/commit/eab3b29cb96e837f40b0f328da1266ea9b512485))

## [0.93.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.92.1...ecosystem-v0.93.0) (2026-12-17)


### Features

* record the tokens of every plugin model call :abacus: ([#703](https://github.com/onlooker-community/ecosystem/issues/703)) ([3c0516b](https://github.com/onlooker-community/ecosystem/commit/3c0516b5470f6438fd8c840f8a3e9d0d6ed61fc4))

## [0.92.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.92.0...ecosystem-v0.92.1) (2026-12-17)


### Bug Fixes

* **scribe:** file a document where the session started :house: ([#700](https://github.com/onlooker-community/ecosystem/issues/700)) ([df92576](https://github.com/onlooker-community/ecosystem/commit/df925764a3257ab8eff2cf66670d8a7a4ffee5a7))

## [0.92.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.91.7...ecosystem-v0.92.0) (2026-12-16)


### Features

* **customs:** ask before destructive git and rm commands :stop_sign: ([#697](https://github.com/onlooker-community/ecosystem/issues/697)) ([69b8192](https://github.com/onlooker-community/ecosystem/commit/69b81921a25e471b789b2d4598a5ebfa3f471ef5))

## [0.91.7](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.91.6...ecosystem-v0.91.7) (2026-12-15)


### Performance Improvements

* emit session.start without making SessionStart wait for it :hourglass_flowing_sand: ([#694](https://github.com/onlooker-community/ecosystem/issues/694)) ([9742eaf](https://github.com/onlooker-community/ecosystem/commit/9742eaf031f2f90945e1835713257990387d4c9a))

## [0.91.6](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.91.5...ecosystem-v0.91.6) (2026-12-15)


### Bug Fixes

* stop shipping config keys that no code acts on :broom: ([#690](https://github.com/onlooker-community/ecosystem/issues/690)) ([07bc978](https://github.com/onlooker-community/ecosystem/commit/07bc978813a799625de81f9ad469a3da3164525e))

## [0.91.5](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.91.4...ecosystem-v0.91.5) (2026-12-15)


### Bug Fixes

* **warden:** judge the content warden read, & and all :jigsaw: ([#688](https://github.com/onlooker-community/ecosystem/issues/688)) ([c4b45db](https://github.com/onlooker-community/ecosystem/commit/c4b45dbe025498de8ac177ba8b998030d19eedd3))

## [0.91.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.91.3...ecosystem-v0.91.4) (2026-12-15)


### Bug Fixes

* **warden:** escalate through the session's claude, not a raw API key :key: ([#686](https://github.com/onlooker-community/ecosystem/issues/686)) ([a26e97a](https://github.com/onlooker-community/ecosystem/commit/a26e97a936d0969ba8c4b6bf178a13a6876edc3f))

## [0.91.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.91.2...ecosystem-v0.91.3) (2026-12-14)


### Bug Fixes

* **compass:** judge the write the person asked for :compass: ([#684](https://github.com/onlooker-community/ecosystem/issues/684)) ([355e401](https://github.com/onlooker-community/ecosystem/commit/355e401b932aa7203f422fc567e645d013471e51))

## [0.91.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.91.1...ecosystem-v0.91.2) (2026-12-14)


### Bug Fixes

* **ecosystem:** rotate logs/ into monthly segments and expire them :scissors: ([#680](https://github.com/onlooker-community/ecosystem/issues/680)) ([4bea50b](https://github.com/onlooker-community/ecosystem/commit/4bea50b4407128e9995009e80e504e7417c0cf32))

## [0.91.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.91.0...ecosystem-v0.91.1) (2026-12-13)


### Bug Fixes

* **ecosystem:** redact secrets before they reach the event log :lock: ([#678](https://github.com/onlooker-community/ecosystem/issues/678)) ([6d6aa0d](https://github.com/onlooker-community/ecosystem/commit/6d6aa0d2e875c95f8dc5089479417b8db77eac64))

## [0.91.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.90.3...ecosystem-v0.91.0) (2026-12-13)


### Features

* **marketplace:** group plugins by category in /plugin :card_index_dividers: ([#671](https://github.com/onlooker-community/ecosystem/issues/671)) ([03ca506](https://github.com/onlooker-community/ecosystem/commit/03ca5066233ba21f4da16f43228355b97c4ce173))

## [0.90.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.90.2...ecosystem-v0.90.3) (2026-12-13)


### Bug Fixes

* **scribe:** drop a dependency field Claude Code never read :link: ([#672](https://github.com/onlooker-community/ecosystem/issues/672)) ([603c08a](https://github.com/onlooker-community/ecosystem/commit/603c08abaf19e092a22cfab125ddb9064069972c))

## [0.90.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.90.1...ecosystem-v0.90.2) (2026-12-12)


### Bug Fixes

* **compass:** let the evaluator see what the user asked for :compass: ([#669](https://github.com/onlooker-community/ecosystem/issues/669)) ([faee7a4](https://github.com/onlooker-community/ecosystem/commit/faee7a443f1a4fe1ef8239bb8983e2ecdf5053cf))

## [0.90.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.90.0...ecosystem-v0.90.1) (2026-12-12)


### Bug Fixes

* **compass:** stop counting quoted text as a write :speech_balloon: ([#667](https://github.com/onlooker-community/ecosystem/issues/667)) ([122864b](https://github.com/onlooker-community/ecosystem/commit/122864b6ada1d82fd2e69e50d59ec438e55cdd0d))

## [0.90.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.89.8...ecosystem-v0.90.0) (2026-12-11)


### Features

* **emitter:** stamp each event with the plugin version that sent it :label: ([#666](https://github.com/onlooker-community/ecosystem/issues/666)) ([901b3f1](https://github.com/onlooker-community/ecosystem/commit/901b3f1f907a0ab460aa934352528d45a62a6c72))


### Bug Fixes

* **scribe:** read the whole transcript before capping it :scroll: ([#663](https://github.com/onlooker-community/ecosystem/issues/663)) ([a3e864a](https://github.com/onlooker-community/ecosystem/commit/a3e864adedb524572163b2d6ec0420e70f529a1d))

## [0.89.8](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.89.7...ecosystem-v0.89.8) (2026-12-11)


### Bug Fixes

* **compass:** let the evaluator see the write it is judging :eyeglasses: ([#661](https://github.com/onlooker-community/ecosystem/issues/661)) ([d244050](https://github.com/onlooker-community/ecosystem/commit/d2440507aaafb45635e7b2e22cb66f3d5ed8d26e))

## [0.89.7](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.89.6...ecosystem-v0.89.7) (2026-12-10)


### Bug Fixes

* **compass:** cap the evaluator's excerpt as a whole, not per line :scissors: ([#659](https://github.com/onlooker-community/ecosystem/issues/659)) ([faa7fbb](https://github.com/onlooker-community/ecosystem/commit/faa7fbb5c52b4607cac2daf915d7b9dbe78f6b76))

## [0.89.6](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.89.5...ecosystem-v0.89.6) (2026-12-09)


### Bug Fixes

* **plugins:** run the session's claude, and say why it failed :mag: ([#655](https://github.com/onlooker-community/ecosystem/issues/655)) ([15c0476](https://github.com/onlooker-community/ecosystem/commit/15c0476ff2c365b3979943d5f894e040f79f1a65))

## [0.89.5](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.89.4...ecosystem-v0.89.5) (2026-12-09)


### Bug Fixes

* **warden:** let the evaluator judge send verbs near tokens :mag: ([#653](https://github.com/onlooker-community/ecosystem/issues/653)) ([540cd6b](https://github.com/onlooker-community/ecosystem/commit/540cd6b3675cd54b87057da8bae74791c621c82b))

## [0.89.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.89.3...ecosystem-v0.89.4) (2026-12-07)


### Bug Fixes

* **warden:** let only the user's own prompt reopen the gate :key: ([#651](https://github.com/onlooker-community/ecosystem/issues/651)) ([2dd497b](https://github.com/onlooker-community/ecosystem/commit/2dd497b450de47c15539c3184eca3ec150e2ebf1))

## [0.89.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.89.2...ecosystem-v0.89.3) (2026-12-06)


### Bug Fixes

* **plugins:** give every nested claude call only its prompt :shushing_face: ([#649](https://github.com/onlooker-community/ecosystem/issues/649)) ([fe66c42](https://github.com/onlooker-community/ecosystem/commit/fe66c4256eebc9f04c406b148610aefc47f4c3e5))

## [0.89.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.89.1...ecosystem-v0.89.2) (2026-12-06)


### Bug Fixes

* **compass:** finish checks in time and let read-only Bash through :compass: ([#647](https://github.com/onlooker-community/ecosystem/issues/647)) ([3919d5c](https://github.com/onlooker-community/ecosystem/commit/3919d5cb08ffc33f3b6dd8ef289ac055a30a0c24))

## [0.89.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.89.0...ecosystem-v0.89.1) (2026-12-06)


### Bug Fixes

* **warden:** stop closing the gate on ordinary source files :see_no_evil: ([#645](https://github.com/onlooker-community/ecosystem/issues/645)) ([80e846d](https://github.com/onlooker-community/ecosystem/commit/80e846da1b774e8dbf85afc5b69a2dc9fccd5766))

## [0.89.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.88.0...ecosystem-v0.89.0) (2026-12-01)


### Features

* **librarian:** retire the justify path and auto-confirm :scissors: ([#641](https://github.com/onlooker-community/ecosystem/issues/641)) ([f473579](https://github.com/onlooker-community/ecosystem/commit/f473579018225266294642e67d669f3805736242))

## [0.88.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.87.0...ecosystem-v0.88.0) (2026-11-29)


### Features

* **librarian:** correct a lesson's scope :dart: ([#639](https://github.com/onlooker-community/ecosystem/issues/639)) ([dfff304](https://github.com/onlooker-community/ecosystem/commit/dfff3040dae5a2d9cc06543d27b6b049661525de))

## [0.87.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.86.0...ecosystem-v0.87.0) (2026-11-28)


### Features

* **librarian:** nominate or keep local a lesson :ballot_box: ([#637](https://github.com/onlooker-community/ecosystem/issues/637)) ([434dd91](https://github.com/onlooker-community/ecosystem/commit/434dd9130e4f448c409cbaccc331c78cb2bbcdf6))

## [0.86.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.85.0...ecosystem-v0.86.0) (2026-11-27)


### Features

* **librarian:** derive a lesson's scope from observed versions ([#635](https://github.com/onlooker-community/ecosystem/issues/635)) ([d19f3ca](https://github.com/onlooker-community/ecosystem/commit/d19f3ca4f0598ff2fc7a17c15611c971e38cded0))

## [0.85.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.84.0...ecosystem-v0.85.0) (2026-11-26)


### Features

* **librarian:** read a lesson's versions from the project ([#632](https://github.com/onlooker-community/ecosystem/issues/632)) ([741a972](https://github.com/onlooker-community/ecosystem/commit/741a9726cd369d301780f795f62810b9928964f1))

## [0.84.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.83.0...ecosystem-v0.84.0) (2026-11-24)


### Features

* **tribunal:** ask what to do with rejected work :scales: ([#629](https://github.com/onlooker-community/ecosystem/issues/629)) ([c0eaa76](https://github.com/onlooker-community/ecosystem/commit/c0eaa76fee3360af32c09e3d2ad28df20c659698))

## [0.83.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.82.6...ecosystem-v0.83.0) (2026-11-22)


### Features

* **librarian:** let a person correct a lesson's text at confirm :pencil2: ([#627](https://github.com/onlooker-community/ecosystem/issues/627)) ([0ba1907](https://github.com/onlooker-community/ecosystem/commit/0ba190776cb6ac30a7356b266d7cf47ef2b33fd5))

## [0.82.6](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.82.5...ecosystem-v0.82.6) (2026-11-22)


### Bug Fixes

* **librarian:** put the project on events the CLI emits :label: ([#625](https://github.com/onlooker-community/ecosystem/issues/625)) ([5336de0](https://github.com/onlooker-community/ecosystem/commit/5336de0ba979fb38b04077cc8f82c347ee8532f8))

## [0.82.5](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.82.4...ecosystem-v0.82.5) (2026-11-22)


### Bug Fixes

* write each event in one append so hooks can't tear it :scissors: ([#622](https://github.com/onlooker-community/ecosystem/issues/622)) ([f5e0d30](https://github.com/onlooker-community/ecosystem/commit/f5e0d30779cb3d6951234dd7a6a29f80c4c0e28d))

## [0.82.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.82.3...ecosystem-v0.82.4) (2026-11-21)


### Bug Fixes

* **counsel:** read the event log past a torn line :mag: ([#619](https://github.com/onlooker-community/ecosystem/issues/619)) ([7e9b73f](https://github.com/onlooker-community/ecosystem/commit/7e9b73f94114086b3d2e98bf341d3b7833f0eba5))

## [0.82.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.82.2...ecosystem-v0.82.3) (2026-11-21)


### Performance Improvements

* ask git only what SessionStart hooks don't already know :scissors: ([#617](https://github.com/onlooker-community/ecosystem/issues/617)) ([98b0fbf](https://github.com/onlooker-community/ecosystem/commit/98b0fbf79c44d46c31cb63251d037bc4cc64ccbe))

## [0.82.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.82.1...ecosystem-v0.82.2) (2026-11-21)


### Performance Improvements

* **bursar:** start 14 fewer processes before SessionStart returns :scissors: ([#615](https://github.com/onlooker-community/ecosystem/issues/615)) ([bd6bb51](https://github.com/onlooker-community/ecosystem/commit/bd6bb51556b33293c3df550e4c273a772ca53471))

## [0.82.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.82.0...ecosystem-v0.82.1) (2026-11-19)


### Bug Fixes

* **lock:** never vacate a live lock while breaking a stale one :lock: ([#614](https://github.com/onlooker-community/ecosystem/issues/614)) ([672fd89](https://github.com/onlooker-community/ecosystem/commit/672fd89b7298bb5f15fb9701676d973502410d7c))


### Performance Improvements

* **librarian:** stop sourcing a substrate session-start never calls :scissors: ([#612](https://github.com/onlooker-community/ecosystem/issues/612)) ([636290c](https://github.com/onlooker-community/ecosystem/commit/636290c897071f7488af3b569372cb1f27e0cf72))

## [0.82.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.81.0...ecosystem-v0.82.0) (2026-11-16)


### Features

* **tribunal:** nudge toward /tribunal at Stop, free :bell: ([#610](https://github.com/onlooker-community/ecosystem/issues/610)) ([b42ec7b](https://github.com/onlooker-community/ecosystem/commit/b42ec7b589217a858acab91e6f8b890fe639548b))

## [0.81.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.80.4...ecosystem-v0.81.0) (2026-11-14)


### Features

* **librarian:** let unattended lessons finish without a person :hourglass: ([#607](https://github.com/onlooker-community/ecosystem/issues/607)) ([dace75e](https://github.com/onlooker-community/ecosystem/commit/dace75eff84a6c8aa0127dbd61a961869f8d14d0))
* **librarian:** say when approved lessons haven't reached the pool :outbox_tray: ([#609](https://github.com/onlooker-community/ecosystem/issues/609)) ([f58a835](https://github.com/onlooker-community/ecosystem/commit/f58a8351c36ea45caa689335192c4a641dffddd1))

## [0.80.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.80.3...ecosystem-v0.80.4) (2026-11-13)


### Performance Improvements

* parse each SessionStart payload once, and hash without cut :scissors: ([#602](https://github.com/onlooker-community/ecosystem/issues/602)) ([8dc2e03](https://github.com/onlooker-community/ecosystem/commit/8dc2e0383308a17fdb8f5752706bdc02ad43252c))

## [0.80.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.80.2...ecosystem-v0.80.3) (2026-11-13)


### Bug Fixes

* **archivist:** warm the inject cache where its artifacts are written :fire: ([#600](https://github.com/onlooker-community/ecosystem/issues/600)) ([815b9d1](https://github.com/onlooker-community/ecosystem/commit/815b9d11b616555b9187e84ecd98b034346895d4))

## [0.80.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.80.1...ecosystem-v0.80.2) (2026-11-11)


### Bug Fixes

* **lint:** take liveness's project key from the canonical lib :link: ([#597](https://github.com/onlooker-community/ecosystem/issues/597)) ([40bd788](https://github.com/onlooker-community/ecosystem/commit/40bd7888e49b639577ccbfe8aaa265cd996eb17f))

## [0.80.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.80.0...ecosystem-v0.80.1) (2026-11-11)


### Bug Fixes

* **hooks:** derive memory-recall's project key from the one lib :link: ([#595](https://github.com/onlooker-community/ecosystem/issues/595)) ([d069e8d](https://github.com/onlooker-community/ecosystem/commit/d069e8d6a707138a2f53be0dd076ed42557e3be5))

## [0.80.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.79.7...ecosystem-v0.80.0) (2026-11-10)


### Features

* **inspector:** add ${package_root} for workspace-scoped checks :package: ([#593](https://github.com/onlooker-community/ecosystem/issues/593)) ([ebb5cf2](https://github.com/onlooker-community/ecosystem/commit/ebb5cf2f7733dc406d6d0dfdb5e904b58dc2d3ef))

## [0.79.7](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.79.6...ecosystem-v0.79.7) (2026-11-10)


### Bug Fixes

* **archivist:** answer SessionStart from a cached injection :ice_cube: ([#590](https://github.com/onlooker-community/ecosystem/issues/590)) ([f2afa32](https://github.com/onlooker-community/ecosystem/commit/f2afa329679483b606c2ee443c15453496e66767))

## [0.79.6](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.79.5...ecosystem-v0.79.6) (2026-11-10)


### Bug Fixes

* **archivist:** mine commits off the SessionEnd clock :door: ([#588](https://github.com/onlooker-community/ecosystem/issues/588)) ([52741ef](https://github.com/onlooker-community/ecosystem/commit/52741eff35bf2402a71ef461bb0ef21f2be3f7bc))

## [0.79.5](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.79.4...ecosystem-v0.79.5) (2026-11-10)


### Performance Improvements

* answer config_get from a table the config load builds :card_index: ([#586](https://github.com/onlooker-community/ecosystem/issues/586)) ([34c8b93](https://github.com/onlooker-community/ecosystem/commit/34c8b93ddfc7565a1dfc5a857ea467a099fd3d9c))

## [0.79.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.79.3...ecosystem-v0.79.4) (2026-11-09)


### Performance Improvements

* start fewer processes in the libs every hook loads :feather: ([#584](https://github.com/onlooker-community/ecosystem/issues/584)) ([dad527e](https://github.com/onlooker-community/ecosystem/commit/dad527ee3dd2b8b8bf95879939c36f9cc2c56fcc))

## [0.79.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.79.2...ecosystem-v0.79.3) (2026-11-08)


### Bug Fixes

* **librarian:** read lesson proposals once at SessionStart :scissors: ([#582](https://github.com/onlooker-community/ecosystem/issues/582)) ([e48467e](https://github.com/onlooker-community/ecosystem/commit/e48467e99fdc9fbd1ea154ce71408689a7310997))

## [0.79.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.79.1...ecosystem-v0.79.2) (2026-11-08)


### Bug Fixes

* **cartographer:** find global instruction files in CLAUDE_CONFIG_DIR :compass: ([#580](https://github.com/onlooker-community/ecosystem/issues/580)) ([c1b2759](https://github.com/onlooker-community/ecosystem/commit/c1b275902c025e49afb7d18de88578280a10dcf8))

## [0.79.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.79.0...ecosystem-v0.79.1) (2026-11-08)


### Bug Fixes

* **bursar:** replay the sessions SessionEnd failed to record :recycle: ([#578](https://github.com/onlooker-community/ecosystem/issues/578)) ([0e50881](https://github.com/onlooker-community/ecosystem/commit/0e50881cf2b5ddb69ebeb2416e2dd8aa70de2e21))

## [0.79.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.78.3...ecosystem-v0.79.0) (2026-11-08)


### Features

* **session:** tell a spawned session from a person's :mag: ([#576](https://github.com/onlooker-community/ecosystem/issues/576)) ([6fab898](https://github.com/onlooker-community/ecosystem/commit/6fab898596eaa7a378d4185d1391a12ab1184937))

## [0.78.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.78.2...ecosystem-v0.78.3) (2026-11-08)


### Bug Fixes

* **cartographer:** drop chunking config that nothing reads :scissors: ([#573](https://github.com/onlooker-community/ecosystem/issues/573)) ([cb6ce60](https://github.com/onlooker-community/ecosystem/commit/cb6ce605154f47595ec3717ca21d5c3ad63d829c))

## [0.78.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.78.1...ecosystem-v0.78.2) (2026-11-08)


### Performance Improvements

* **currency:** drop python3 and stop waiting on node :zap: ([#570](https://github.com/onlooker-community/ecosystem/issues/570)) ([0bc210f](https://github.com/onlooker-community/ecosystem/commit/0bc210f9194754b537f978f55e3afd728c78cc9e))

## [0.78.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.78.0...ecosystem-v0.78.1) (2026-11-08)


### Performance Improvements

* **emit:** find the emitter in one sort, not one per version :zap: ([#568](https://github.com/onlooker-community/ecosystem/issues/568)) ([2bc0d0e](https://github.com/onlooker-community/ecosystem/commit/2bc0d0eccef4ef3e5e56f1a9dc8f5fd844ab384c))

## [0.78.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.77.1...ecosystem-v0.78.0) (2026-11-07)


### Features

* **hook-health:** record which kind of SessionStart a run was :mag: ([#566](https://github.com/onlooker-community/ecosystem/issues/566)) ([b2413cb](https://github.com/onlooker-community/ecosystem/commit/b2413cb670502823d8688ad27b0dbeb2cebef7f3))

## [0.77.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.77.0...ecosystem-v0.77.1) (2026-11-07)


### Performance Improvements

* **archivist:** stop paying locale and regex costs to rank :scissors: ([#564](https://github.com/onlooker-community/ecosystem/issues/564)) ([82de943](https://github.com/onlooker-community/ecosystem/commit/82de943418fdf9a1176674e973cf684ad51e8faa))

## [0.77.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.22...ecosystem-v0.77.0) (2026-11-07)


### Features

* **storage:** sweep the store on a schedule :broom: ([#562](https://github.com/onlooker-community/ecosystem/issues/562)) ([d30f522](https://github.com/onlooker-community/ecosystem/commit/d30f522e145f36a5ebe042502609060f62da6b2e))

## [0.76.22](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.21...ecosystem-v0.76.22) (2026-11-07)


### Bug Fixes

* **librarian:** give the classifier its prompt and nothing else :see_no_evil: ([#558](https://github.com/onlooker-community/ecosystem/issues/558)) ([8124920](https://github.com/onlooker-community/ecosystem/commit/81249206cb84c2a226bbced1fb7de262e76f52e4))

## [0.76.21](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.20...ecosystem-v0.76.21) (2026-11-06)


### Bug Fixes

* **librarian:** let the classifier name the memory a proposal repeats :mag: ([#555](https://github.com/onlooker-community/ecosystem/issues/555)) ([ba38173](https://github.com/onlooker-community/ecosystem/commit/ba38173a4aa6ad3c5a06b48229f22c3316050189))

## [0.76.20](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.19...ecosystem-v0.76.20) (2026-11-06)


### Bug Fixes

* **scribe:** report a distill pass that breaks partway :rotating_light: ([#553](https://github.com/onlooker-community/ecosystem/issues/553)) ([9ed62a6](https://github.com/onlooker-community/ecosystem/commit/9ed62a6bb5ab6de8eef635248a02796cfced672c))

## [0.76.19](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.18...ecosystem-v0.76.19) (2026-11-06)


### Bug Fixes

* **scribe:** stop stamping local time with a UTC suffix :clock3: ([#552](https://github.com/onlooker-community/ecosystem/issues/552)) ([15df6a7](https://github.com/onlooker-community/ecosystem/commit/15df6a71a673c20cffd876cef31d5c71cc2ab246))


### Performance Improvements

* **curator:** stop the scan budget paying to read its own clock :stopwatch: ([#550](https://github.com/onlooker-community/ecosystem/issues/550)) ([fd6222c](https://github.com/onlooker-community/ecosystem/commit/fd6222cb6fcfd750bfa05bf990ab05f5221092cd))

## [0.76.18](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.17...ecosystem-v0.76.18) (2026-11-06)


### Bug Fixes

* **librarian:** stop scoring lessons on how little they leak :scales: ([#548](https://github.com/onlooker-community/ecosystem/issues/548)) ([d518508](https://github.com/onlooker-community/ecosystem/commit/d5185084fdefd08a713604f5f61295b2f042816b))

## [0.76.17](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.16...ecosystem-v0.76.17) (2026-11-05)


### Bug Fixes

* **curator:** resolve the fallback store under CLAUDE_CONFIG_DIR :compass: ([#542](https://github.com/onlooker-community/ecosystem/issues/542)) ([ca807c1](https://github.com/onlooker-community/ecosystem/commit/ca807c1aa27cbc794d2f513de0437abaa045af24))

## [0.76.16](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.15...ecosystem-v0.76.16) (2026-11-04)


### Bug Fixes

* **tribunal:** judge only this session's files at Stop :dart: ([#539](https://github.com/onlooker-community/ecosystem/issues/539)) ([b126c8a](https://github.com/onlooker-community/ecosystem/commit/b126c8acc471410b906ad3b1b3427273a2d8ab6b))

## [0.76.15](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.14...ecosystem-v0.76.15) (2026-11-03)


### Bug Fixes

* **curator:** scan in the background while the surfacer is off :zap: ([#537](https://github.com/onlooker-community/ecosystem/issues/537)) ([7abe2b1](https://github.com/onlooker-community/ecosystem/commit/7abe2b175696f6c40a2101bc74450acd7cb34330))

## [0.76.14](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.13...ecosystem-v0.76.14) (2026-11-03)


### Bug Fixes

* **archivist:** parse the corpus once per injection :zap: ([#535](https://github.com/onlooker-community/ecosystem/issues/535)) ([7109996](https://github.com/onlooker-community/ecosystem/commit/7109996b6d31dd2a2a0f2e988414b1f226906698))

## [0.76.13](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.12...ecosystem-v0.76.13) (2026-11-03)


### Bug Fixes

* **librarian:** list lessons in one read, not one per file :zap: ([#533](https://github.com/onlooker-community/ecosystem/issues/533)) ([4513084](https://github.com/onlooker-community/ecosystem/commit/45130847a6f1fe69101fcfb2f7d65163b928377b))

## [0.76.12](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.11...ecosystem-v0.76.12) (2026-11-02)


### Bug Fixes

* **curator:** run the checks and quiet the noise :mute: ([#531](https://github.com/onlooker-community/ecosystem/issues/531)) ([7e8aa20](https://github.com/onlooker-community/ecosystem/commit/7e8aa20b44f8b53fa4be6f9580bf29cce8c332d5))

## [0.76.11](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.10...ecosystem-v0.76.11) (2026-11-01)


### Bug Fixes

* **skills:** give skill runs their real session ID :label: ([#529](https://github.com/onlooker-community/ecosystem/issues/529)) ([39a435c](https://github.com/onlooker-community/ecosystem/commit/39a435cc5f6f2d6e6897f0bb049aab4914e3d61f))

## [0.76.10](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.9...ecosystem-v0.76.10) (2026-11-01)


### Bug Fixes

* **skills:** make skill shell blocks run from the tool shell :shell: ([#527](https://github.com/onlooker-community/ecosystem/issues/527)) ([dbbaee2](https://github.com/onlooker-community/ecosystem/commit/dbbaee23a28e1d6c3853b6b4d44ff00410503388))

## [0.76.9](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.8...ecosystem-v0.76.9) (2026-11-01)


### Bug Fixes

* **hooks:** stop paying process starts per memory at startup :hourglass_flowing_sand: ([#525](https://github.com/onlooker-community/ecosystem/issues/525)) ([a459fbb](https://github.com/onlooker-community/ecosystem/commit/a459fbb60cce9e9978104423c77d31c509978136))

## [0.76.8](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.7...ecosystem-v0.76.8) (2026-10-31)


### Bug Fixes

* **lineage:** stop crediting unhooked changes to the observer :ghost: ([#523](https://github.com/onlooker-community/ecosystem/issues/523)) ([7b314b7](https://github.com/onlooker-community/ecosystem/commit/7b314b7542d091f41eac62ba0d4954a9dee61179))

## [0.76.7](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.6...ecosystem-v0.76.7) (2026-10-31)


### Bug Fixes

* **librarian:** give promoted memories a recall hook :mag: ([#521](https://github.com/onlooker-community/ecosystem/issues/521)) ([570cda8](https://github.com/onlooker-community/ecosystem/commit/570cda8d9196d971e30b257699eef67884613d75))

## [0.76.6](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.5...ecosystem-v0.76.6) (2026-10-29)


### Bug Fixes

* **librarian:** stop drop events starving the watermark :unlock: ([#519](https://github.com/onlooker-community/ecosystem/issues/519)) ([21b41d7](https://github.com/onlooker-community/ecosystem/commit/21b41d71af0c026c035760e19126d634944714b9))

## [0.76.5](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.4...ecosystem-v0.76.5) (2026-10-28)


### Bug Fixes

* **librarian:** keep the reason an unattended promote refused :memo: ([#517](https://github.com/onlooker-community/ecosystem/issues/517)) ([2e8149e](https://github.com/onlooker-community/ecosystem/commit/2e8149e7629287ab71094abae3ce543af474d094))

## [0.76.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.3...ecosystem-v0.76.4) (2026-10-28)


### Bug Fixes

* **librarian:** say when a judged lesson never promoted :mega: ([#515](https://github.com/onlooker-community/ecosystem/issues/515)) ([3c847ed](https://github.com/onlooker-community/ecosystem/commit/3c847ed940edfd9eeacdb110aca65d5f66489c02))

## [0.76.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.2...ecosystem-v0.76.3) (2026-10-27)


### Bug Fixes

* **historian:** match by terms when the prompt can't embed :lantern: ([#512](https://github.com/onlooker-community/ecosystem/issues/512)) ([c990037](https://github.com/onlooker-community/ecosystem/commit/c990037eea4a20b48a507adec5f16d76dc8e9748))

## [0.76.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.1...ecosystem-v0.76.2) (2026-10-26)


### Bug Fixes

* **customs:** read the host each network tool names :passport_control: ([#509](https://github.com/onlooker-community/ecosystem/issues/509)) ([5b59701](https://github.com/onlooker-community/ecosystem/commit/5b59701f7d10b7c063511a3c7db66ba97e837aeb))

## [0.76.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.76.0...ecosystem-v0.76.1) (2026-10-26)


### Bug Fixes

* **historian:** let retrieval reach chunks that never got a vector :lantern: ([#507](https://github.com/onlooker-community/ecosystem/issues/507)) ([0e42219](https://github.com/onlooker-community/ecosystem/commit/0e4221904f766e15b4c4dcef924695eb8adcc5b3))

## [0.76.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.75.6...ecosystem-v0.76.0) (2026-10-26)


### Features

* **customs:** ask before a secret leaves for the wrong host :passport_control: ([#506](https://github.com/onlooker-community/ecosystem/issues/506)) ([7cb89b5](https://github.com/onlooker-community/ecosystem/commit/7cb89b5551f13fed50aec93a34556c6d951aa93c))
* **historian:** backfill vectors for chunks stored during an outage :seedling: ([#505](https://github.com/onlooker-community/ecosystem/issues/505)) ([e9b03da](https://github.com/onlooker-community/ecosystem/commit/e9b03da383544d873c2be0f4b56fb9a13f7eb86a))


### Bug Fixes

* **librarian:** let the attended jury walk actually record verdicts :scales: ([#503](https://github.com/onlooker-community/ecosystem/issues/503)) ([59d5c05](https://github.com/onlooker-community/ecosystem/commit/59d5c051d52775da1f66923e7a481bb801cd5058))

## [0.75.6](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.75.5...ecosystem-v0.75.6) (2026-10-26)


### Bug Fixes

* **plugins:** report failures as errored, not skipped :rotating_light: ([#501](https://github.com/onlooker-community/ecosystem/issues/501)) ([652685f](https://github.com/onlooker-community/ecosystem/commit/652685f062ebd916fd2d6dce9be2b09e9c3c6db9))

## [0.75.5](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.75.4...ecosystem-v0.75.5) (2026-10-25)


### Bug Fixes

* **librarian:** hand off every kept window, even past budget :package: ([#499](https://github.com/onlooker-community/ecosystem/issues/499)) ([f1f6b3f](https://github.com/onlooker-community/ecosystem/commit/f1f6b3f6d7ab8db4b4145946c6816df93cf5c26d))

## [0.75.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.75.3...ecosystem-v0.75.4) (2026-10-25)


### Bug Fixes

* **librarian:** window scans on write time, not commit time :hourglass: ([#497](https://github.com/onlooker-community/ecosystem/issues/497)) ([1a62c71](https://github.com/onlooker-community/ecosystem/commit/1a62c71bd084e3727eb965a8c6a4862d42c8c7d3))

## [0.75.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.75.2...ecosystem-v0.75.3) (2026-10-25)


### Bug Fixes

* **plugins:** run every nested claude -p with hooks off :scissors: ([#494](https://github.com/onlooker-community/ecosystem/issues/494)) ([c6f4123](https://github.com/onlooker-community/ecosystem/commit/c6f4123f56ba63ff72bf2d17ac6b91fca4e5e349))

## [0.75.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.75.1...ecosystem-v0.75.2) (2026-10-25)


### Bug Fixes

* **librarian:** stop the jury losing verdicts to ${v:-N} :jigsaw: ([#492](https://github.com/onlooker-community/ecosystem/issues/492)) ([b51dfde](https://github.com/onlooker-community/ecosystem/commit/b51dfde207f2bb6941b9a8d4efb1e3fb199cc7e5))

## [0.75.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.75.0...ecosystem-v0.75.1) (2026-10-24)


### Bug Fixes

* **librarian:** let a refusal or a person's "not now" stick :pushpin: ([#489](https://github.com/onlooker-community/ecosystem/issues/489)) ([04b84cf](https://github.com/onlooker-community/ecosystem/commit/04b84cf42336a33e232a84f7749c6dd58aa62f22))

## [0.75.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.74.4...ecosystem-v0.75.0) (2026-10-24)


### Features

* **librarian:** emit lesson pipeline events :loudspeaker: ([#487](https://github.com/onlooker-community/ecosystem/issues/487)) ([bef9351](https://github.com/onlooker-community/ecosystem/commit/bef9351be9cf7101c841a0579760f310a76a4010))

## [0.74.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.74.3...ecosystem-v0.74.4) (2026-10-24)


### Bug Fixes

* **librarian:** tell the justification step it judges the claim :dart: ([#484](https://github.com/onlooker-community/ecosystem/issues/484)) ([26217cd](https://github.com/onlooker-community/ecosystem/commit/26217cd9fc7556a88b22676dfae156bf6829db1a))

## [0.74.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.74.2...ecosystem-v0.74.3) (2026-10-23)


### Bug Fixes

* **librarian:** reclaim a queue lock its worker can't release :unlock: ([#482](https://github.com/onlooker-community/ecosystem/issues/482)) ([2fe8006](https://github.com/onlooker-community/ecosystem/commit/2fe80065e823ee17bf49eda3b726ddec6385cad1))

## [0.74.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.74.1...ecosystem-v0.74.2) (2026-10-23)


### Bug Fixes

* **librarian:** keep a replayed decline the transform didn't judge :anchor: ([#479](https://github.com/onlooker-community/ecosystem/issues/479)) ([aaf5812](https://github.com/onlooker-community/ecosystem/commit/aaf58122faa399f8437d89037c57193608a5c159))

## [0.74.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.74.0...ecosystem-v0.74.1) (2026-10-22)


### Bug Fixes

* **librarian:** let a commit-mined lesson name no session ([#477](https://github.com/onlooker-community/ecosystem/issues/477)) ([2d86904](https://github.com/onlooker-community/ecosystem/commit/2d869049ce0cf92272b6441432e8045453266454))

## [0.74.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.73.0...ecosystem-v0.74.0) (2026-10-21)


### Features

* **librarian:** say why the model refused a parked lesson :speech_balloon: ([#473](https://github.com/onlooker-community/ecosystem/issues/473)) ([7ed8e2e](https://github.com/onlooker-community/ecosystem/commit/7ed8e2e463db0a24c07883633f503b0c5b3b2c12))


### Bug Fixes

* **tests:** never let a skipped bats file read as a pass :mag: ([#472](https://github.com/onlooker-community/ecosystem/issues/472)) ([de74945](https://github.com/onlooker-community/ecosystem/commit/de7494554503f506cabaf904775886b4a8c799f1))

## [0.73.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.72.1...ecosystem-v0.73.0) (2026-10-21)


### Features

* **librarian:** tell lesson judges what each criterion means :ledger: ([#469](https://github.com/onlooker-community/ecosystem/issues/469)) ([64a8c4d](https://github.com/onlooker-community/ecosystem/commit/64a8c4d29846997b08c33ac76c15a9e382f763f0))


### Bug Fixes

* **librarian:** judge parked lessons with their justification :mag: ([#471](https://github.com/onlooker-community/ecosystem/issues/471)) ([2edde67](https://github.com/onlooker-community/ecosystem/commit/2edde6749ca20e1c114dc45767bc4dccaea8fdaf))

## [0.72.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.72.0...ecosystem-v0.72.1) (2026-10-18)


### Bug Fixes

* **archivist:** let a mining backlog drain instead of wedging :unlock: ([#466](https://github.com/onlooker-community/ecosystem/issues/466)) ([31358fa](https://github.com/onlooker-community/ecosystem/commit/31358fa1bf002edbcd70c3b91605c212c84b6290))

## [0.72.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.71.1...ecosystem-v0.72.0) (2026-10-18)


### Features

* **librarian:** measure the lesson transform against a batch :microscope: ([#452](https://github.com/onlooker-community/ecosystem/issues/452)) ([a0445f6](https://github.com/onlooker-community/ecosystem/commit/a0445f6810e7c5353463fbe28d65b2ae8a15b598))
* **tribunal:** say why the gate judged nothing :mag: ([#458](https://github.com/onlooker-community/ecosystem/issues/458)) ([3c8d1b1](https://github.com/onlooker-community/ecosystem/commit/3c8d1b1ae277184193f9994bec9894a6fc7d2cfb))


### Bug Fixes

* **archivist:** a body of only metadata is not a rationale :broom: ([#457](https://github.com/onlooker-community/ecosystem/issues/457)) ([cf462d2](https://github.com/onlooker-community/ecosystem/commit/cf462d259dba123b69bb091ef8be96d726bbf3f1))
* **archivist:** make a re-mine overwrite, the way its id promised :recycle: ([#455](https://github.com/onlooker-community/ecosystem/issues/455)) ([23c7e65](https://github.com/onlooker-community/ecosystem/commit/23c7e65d2193b0e785b0e1731db7fa6a2eb04da2))
* **counsel:** describe the whole window, sample its recent end :telescope: ([#442](https://github.com/onlooker-community/ecosystem/issues/442)) ([3794f5b](https://github.com/onlooker-community/ecosystem/commit/3794f5b3c43f505cd329fb7074b2b2957ffa5215))
* **counsel:** map every shipped plugin to a signal class :telescope: ([#441](https://github.com/onlooker-community/ecosystem/issues/441)) ([1967ad1](https://github.com/onlooker-community/ecosystem/commit/1967ad109abfd5d06efa4a9a6cc31c594679d80f))
* **librarian:** let a dispatched judge actually answer :detective: ([#450](https://github.com/onlooker-community/ecosystem/issues/450)) ([061faf6](https://github.com/onlooker-community/ecosystem/commit/061faf6435a8b64a232e217bf3e4f049f2d18d4e))
* **release:** anchor the root version to a tag that exists :anchor: ([#463](https://github.com/onlooker-community/ecosystem/issues/463)) ([748ef0c](https://github.com/onlooker-community/ecosystem/commit/748ef0c941d7f03b67c40e9293bb73b692526166))
* **release:** restore the ecosystem version above 0.71.2 :relieved: ([#461](https://github.com/onlooker-community/ecosystem/issues/461)) ([09727fb](https://github.com/onlooker-community/ecosystem/commit/09727fb238630260fd955e8a6c2f2aef81fb0c19))
* **secrets:** close historian's two leaked shapes :relieved: ([#447](https://github.com/onlooker-community/ecosystem/issues/447)) ([1ea3ac5](https://github.com/onlooker-community/ecosystem/commit/1ea3ac5d9a99aa185e2446b080b4ffe8eb70fb2d))

## [0.71.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.71.1...ecosystem-v0.71.2) (2026-10-14)


### Bug Fixes

* **counsel:** map every shipped plugin to a signal class :telescope: ([#441](https://github.com/onlooker-community/ecosystem/issues/441)) ([1967ad1](https://github.com/onlooker-community/ecosystem/commit/1967ad109abfd5d06efa4a9a6cc31c594679d80f))

## [0.71.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.71.0...ecosystem-v0.71.1) (2026-10-13)


### Performance Improvements

* **project-key:** try the fast hash tiers first :zap: ([#437](https://github.com/onlooker-community/ecosystem/issues/437)) ([9a5a3ab](https://github.com/onlooker-community/ecosystem/commit/9a5a3ab2eaeb2e00a4d16c50f39eb070ebf62e78))

## [0.71.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.70.7...ecosystem-v0.71.0) (2026-10-12)


### Features

* **envelope:** attribute every event to a repository :world_map: ([#435](https://github.com/onlooker-community/ecosystem/issues/435)) ([ab3fe4d](https://github.com/onlooker-community/ecosystem/commit/ab3fe4d1fd2c6f11d1284a8515efed732ef2aafb))

## [0.70.7](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.70.6...ecosystem-v0.70.7) (2026-10-11)


### Bug Fixes

* **plugins:** one project-key lib, not thirteen :detective: ([#432](https://github.com/onlooker-community/ecosystem/issues/432)) ([598b670](https://github.com/onlooker-community/ecosystem/commit/598b670195bc6e717f3172bd06c240a70b39ee73))

## [0.70.6](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.70.5...ecosystem-v0.70.6) (2026-10-10)


### Bug Fixes

* **inspector:** watch file changes, not tool names :eyes: ([#429](https://github.com/onlooker-community/ecosystem/issues/429)) ([9801770](https://github.com/onlooker-community/ecosystem/commit/98017701be5104ee078028e028258d4b3500dab4))

## [0.70.5](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.70.4...ecosystem-v0.70.5) (2026-10-09)


### Bug Fixes

* **compass:** validate the model's reply before awk sees it :detective: ([#427](https://github.com/onlooker-community/ecosystem/issues/427)) ([a18f87f](https://github.com/onlooker-community/ecosystem/commit/a18f87fcf84790897babb8cdadd8a479ee8c53e7))

## [0.70.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.70.3...ecosystem-v0.70.4) (2026-10-09)


### Bug Fixes

* **compass:** read config ints as ints :checkered_flag: ([#424](https://github.com/onlooker-community/ecosystem/issues/424)) ([4505b64](https://github.com/onlooker-community/ecosystem/commit/4505b645c7cf165e394e7da2f62b79fbb8d0ec84))

## [0.70.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.70.2...ecosystem-v0.70.3) (2026-10-08)


### Bug Fixes

* **plugins:** read config ints as ints in the user-scope five :shield: ([#422](https://github.com/onlooker-community/ecosystem/issues/422)) ([8689641](https://github.com/onlooker-community/ecosystem/commit/8689641c1d92fcaab67af25328104e0094fe5fd6))

## [0.70.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.70.1...ecosystem-v0.70.2) (2026-10-08)


### Bug Fixes

* **historian:** read config ints as ints :shield: ([#420](https://github.com/onlooker-community/ecosystem/issues/420)) ([0ac35ea](https://github.com/onlooker-community/ecosystem/commit/0ac35eac5a564c212e5e95a4a68774f46ca0a016))

## [0.70.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.70.0...ecosystem-v0.70.1) (2026-10-05)


### Bug Fixes

* **curator:** read the scan budget as an int, not a string :shield: ([#417](https://github.com/onlooker-community/ecosystem/issues/417)) ([4d04e3d](https://github.com/onlooker-community/ecosystem/commit/4d04e3dc36f914708ef3a015347488cd15c40bbc))
* **plugins:** read config ints as ints in inspector, librarian, archivist :shield: ([#419](https://github.com/onlooker-community/ecosystem/issues/419)) ([5ac710b](https://github.com/onlooker-community/ecosystem/commit/5ac710bc35b96ea0881fb1e4969378252a48ed43))

## [0.70.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.69.0...ecosystem-v0.70.0) (2026-10-04)


### Features

* **config:** add a validating integer accessor :shield: ([#415](https://github.com/onlooker-community/ecosystem/issues/415)) ([879969e](https://github.com/onlooker-community/ecosystem/commit/879969ecc01cf1e293135d52c77aab4985575221))

## [0.69.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.68.0...ecosystem-v0.69.0) (2026-10-04)


### Features

* **lint:** sweep for bash arithmetic that dies silently :mag: ([#413](https://github.com/onlooker-community/ecosystem/issues/413)) ([c387985](https://github.com/onlooker-community/ecosystem/commit/c387985c679195ef670aecaeaf21b88c51f0fb28))

## [0.68.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.67.0...ecosystem-v0.68.0) (2026-10-04)


### Features

* **echo:** retire the measured-ineffective stop gate :coffin: ([#411](https://github.com/onlooker-community/ecosystem/issues/411)) ([94687fd](https://github.com/onlooker-community/ecosystem/commit/94687fd3dca766a927a48a117887e54e87b079ff))

## [0.67.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.66.1...ecosystem-v0.67.0) (2026-10-04)


### Features

* **historian:** bound and report the retrieval query :mag: ([#409](https://github.com/onlooker-community/ecosystem/issues/409)) ([e5034eb](https://github.com/onlooker-community/ecosystem/commit/e5034ebef508d3c04ccaf597d89a2bd4318cf7cd))

## [0.66.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.66.0...ecosystem-v0.66.1) (2026-10-04)


### Bug Fixes

* **echo:** reject a bad count flag instead of exiting 0 silently :relieved: ([#407](https://github.com/onlooker-community/ecosystem/issues/407)) ([6447776](https://github.com/onlooker-community/ecosystem/commit/644777615da614cf12664374a2bb5638695dd740))

## [0.66.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.65.3...ecosystem-v0.66.0) (2026-10-04)


### Features

* **echo:** measure pairwise discrimination :thinking: ([#405](https://github.com/onlooker-community/ecosystem/issues/405)) ([5305354](https://github.com/onlooker-community/ecosystem/commit/5305354878586eeeeeed962817b0037920ac75ec))

## [0.65.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.65.2...ecosystem-v0.65.3) (2026-10-03)


### Bug Fixes

* **curator:** find the memory store, and stop calling a failure ok :mag: ([#402](https://github.com/onlooker-community/ecosystem/issues/402)) ([5fba0ac](https://github.com/onlooker-community/ecosystem/commit/5fba0ac19aeea5d9625e94f6f773fffd4f0bf688))

## [0.65.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.65.1...ecosystem-v0.65.2) (2026-10-03)


### Bug Fixes

* **librarian:** stop writing memories to a shadow dir :relieved: ([#400](https://github.com/onlooker-community/ecosystem/issues/400)) ([7e0b132](https://github.com/onlooker-community/ecosystem/commit/7e0b1324d659e461086e1522d9416f3e9636025a))

## [0.65.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.65.0...ecosystem-v0.65.1) (2026-09-28)


### Bug Fixes

* **historian:** finish an index, and report what it loses :relieved: ([#398](https://github.com/onlooker-community/ecosystem/issues/398)) ([86fbf12](https://github.com/onlooker-community/ecosystem/commit/86fbf12449241dc72856486faae01dbe6b614595))

## [0.65.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.64.3...ecosystem-v0.65.0) (2026-09-27)


### Features

* **historian:** name the two causes transcript_unavailable merged :mag: ([#397](https://github.com/onlooker-community/ecosystem/issues/397)) ([dac4ab4](https://github.com/onlooker-community/ecosystem/commit/dac4ab4218fd4fe87e3c270b87d13d281b085a4f))


### Bug Fixes

* **historian:** read the transcript shape Claude Code actually writes :mag: ([#395](https://github.com/onlooker-community/ecosystem/issues/395)) ([636436c](https://github.com/onlooker-community/ecosystem/commit/636436c8d8b9be9d679a8e90e3a1d251fb1d37cb))

## [0.64.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.64.2...ecosystem-v0.64.3) (2026-09-27)


### Bug Fixes

* **scribe:** distill on new turns, not on every Stop :recycle: ([#393](https://github.com/onlooker-community/ecosystem/issues/393)) ([d2eef66](https://github.com/onlooker-community/ecosystem/commit/d2eef668aa3d050272ce402d7494aece4d9a3b2f))

## [0.64.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.64.1...ecosystem-v0.64.2) (2026-09-27)


### Bug Fixes

* **scribe:** take the Haiku pass off the Stop path :zap: ([#391](https://github.com/onlooker-community/ecosystem/issues/391)) ([1d1ccc3](https://github.com/onlooker-community/ecosystem/commit/1d1ccc3366db5039fe5ee4a313fc0eae7aafe3b4))

## [0.64.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.64.0...ecosystem-v0.64.1) (2026-09-27)


### Bug Fixes

* **ecosystem:** span beside sum, and refuse mixed-version data :ruler: ([#389](https://github.com/onlooker-community/ecosystem/issues/389)) ([89ed792](https://github.com/onlooker-community/ecosystem/commit/89ed792c8e575424d2780f6bf563629b9f909a54))

## [0.64.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.63.0...ecosystem-v0.64.0) (2026-09-27)


### Features

* **librarian:** run the lesson pipeline with nobody watching :robot: ([#387](https://github.com/onlooker-community/ecosystem/issues/387)) ([798e6b3](https://github.com/onlooker-community/ecosystem/commit/798e6b336239d797f01f20f8ddffb29f55b40625))

## [0.63.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.62.2...ecosystem-v0.63.0) (2026-09-26)


### Features

* **librarian:** admit a lesson that no version range can hold :unlock: ([#384](https://github.com/onlooker-community/ecosystem/issues/384)) ([942d3ac](https://github.com/onlooker-community/ecosystem/commit/942d3ac1bdd5a3570b9c7b70db9e0c2481ddab1e))

## [0.62.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.62.1...ecosystem-v0.62.2) (2026-09-26)


### Bug Fixes

* **librarian:** make the scan budget configurable :stopwatch: ([#382](https://github.com/onlooker-community/ecosystem/issues/382)) ([eba9051](https://github.com/onlooker-community/ecosystem/commit/eba90514883c8d464ecec173f462a5f7b0e1ead3))

## [0.62.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.62.0...ecosystem-v0.62.1) (2026-09-25)


### Bug Fixes

* **changelog:** drop the 0.9.0 backlog dump from the root log :broom: ([#380](https://github.com/onlooker-community/ecosystem/issues/380)) ([8f047a1](https://github.com/onlooker-community/ecosystem/commit/8f047a17b5c85defa74e8746020ab8151ee80b58))

## [0.62.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.61.10...ecosystem-v0.62.0) (2026-09-25)


### Bug Fixes

* **release:** restore the ecosystem version above 0.61.10 :relieved: ([#378](https://github.com/onlooker-community/ecosystem/issues/378)) ([e9bd04b](https://github.com/onlooker-community/ecosystem/commit/e9bd04bb014679bebb85c606941169222de78c1a))
* **test:** stop concurrent bats files sharing one temp directory :lock: ([#376](https://github.com/onlooker-community/ecosystem/issues/376)) ([894f943](https://github.com/onlooker-community/ecosystem/commit/894f9435f2f546ab236916506ad6771f038784eb))

## [0.61.10](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.61.9...ecosystem-v0.61.10) (2026-09-23)


### Bug Fixes

* **echo:** terminate a suite that started and scored nothing :satellite: ([#371](https://github.com/onlooker-community/ecosystem/issues/371)) ([bc2c299](https://github.com/onlooker-community/ecosystem/commit/bc2c299e8bb7d618780caa990c705303cf64cfe5))

## [0.61.9](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.61.8...ecosystem-v0.61.9) (2026-09-22)


### Bug Fixes

* **hook-health:** stop a re-source relabeling lib_schema :relieved: ([#369](https://github.com/onlooker-community/ecosystem/issues/369)) ([ff2868f](https://github.com/onlooker-community/ecosystem/commit/ff2868f0f609ec29a1efcf665d873d0e5185ba82))

## [0.61.8](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.61.7...ecosystem-v0.61.8) (2026-09-21)


### Bug Fixes

* **hook-health:** stop hooks/.. erasing the plugin name :label: ([#367](https://github.com/onlooker-community/ecosystem/issues/367)) ([90af8c1](https://github.com/onlooker-community/ecosystem/commit/90af8c19df9c3536695eaad585608a87a874947d))

## [0.61.7](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.61.6...ecosystem-v0.61.7) (2026-09-20)


### Bug Fixes

* **cartographer:** stop a dead analyzer passing as a clean audit :bell: ([#364](https://github.com/onlooker-community/ecosystem/issues/364)) ([84a4e52](https://github.com/onlooker-community/ecosystem/commit/84a4e52801473a4a258832b1ed87bfd307c268ec))

## [0.61.6](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.61.5...ecosystem-v0.61.6) (2026-09-20)


### Bug Fixes

* **bus-coverage:** tell a clobbered report from a real regression :mag: ([#362](https://github.com/onlooker-community/ecosystem/issues/362)) ([5958573](https://github.com/onlooker-community/ecosystem/commit/59585731bf1948f500652e24387aa6a2997a0017))

## [0.61.5](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.61.4...ecosystem-v0.61.5) (2026-09-20)


### Bug Fixes

* **lineage:** show how much of a change an answer covers :scales: ([#360](https://github.com/onlooker-community/ecosystem/issues/360)) ([39fa76a](https://github.com/onlooker-community/ecosystem/commit/39fa76ac0942c0852341416bd6f953cfc5add7cc))

## [0.61.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.61.3...ecosystem-v0.61.4) (2026-09-20)


### Bug Fixes

* **librarian:** hold the watermark when markers are unavailable :shield: ([#358](https://github.com/onlooker-community/ecosystem/issues/358)) ([b1822c6](https://github.com/onlooker-community/ecosystem/commit/b1822c61b75b64744a116ce94237ca50710cd366))

## [0.61.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.61.2...ecosystem-v0.61.3) (2026-09-20)


### Performance Improvements

* **librarian,curator:** batch the storage read :fast_forward: ([#356](https://github.com/onlooker-community/ecosystem/issues/356)) ([f56e793](https://github.com/onlooker-community/ecosystem/commit/f56e79315b0eb373fbeeefdf8067e71ceafb3b5f))

## [0.61.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.61.1...ecosystem-v0.61.2) (2026-09-20)


### Bug Fixes

* **archivist:** write null when a commit has no session :see_no_evil: ([#355](https://github.com/onlooker-community/ecosystem/issues/355)) ([5474e20](https://github.com/onlooker-community/ecosystem/commit/5474e207ad058acbe11ce31e2828315a01460c37))
* **cartographer:** raise phase timeout above every real pass :relieved: ([#353](https://github.com/onlooker-community/ecosystem/issues/353)) ([73bf4af](https://github.com/onlooker-community/ecosystem/commit/73bf4af86137e1a286f303946f526ab2aacce76f))

## [0.61.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.61.0...ecosystem-v0.61.1) (2026-09-19)


### Performance Improvements

* **bursar:** stop reading the whole event log to find nothing :fast_forward: ([#350](https://github.com/onlooker-community/ecosystem/issues/350)) ([122386b](https://github.com/onlooker-community/ecosystem/commit/122386b7601eebda1e90350a4cff3997ca8f8a56))

## [0.61.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.60.7...ecosystem-v0.61.0) (2026-09-19)


### Features

* **liveness:** tell "not yet" from "cannot run here" :triangular_ruler: ([#348](https://github.com/onlooker-community/ecosystem/issues/348)) ([5166c96](https://github.com/onlooker-community/ecosystem/commit/5166c96e8a930ce63293ba1104b039dbe2d2ec92))

## [0.60.7](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.60.6...ecosystem-v0.60.7) (2026-09-19)


### Bug Fixes

* **archivist:** stop re-serializing the corpus once per artifact :zap: ([#346](https://github.com/onlooker-community/ecosystem/issues/346)) ([9c5f7e9](https://github.com/onlooker-community/ecosystem/commit/9c5f7e9e3c1408eb294bdf8a6485378b86f95ddd))

## [0.60.6](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.60.5...ecosystem-v0.60.6) (2026-09-19)


### Bug Fixes

* **librarian:** stop asking an LLM to answer inside 1500ms :hourglass: ([#344](https://github.com/onlooker-community/ecosystem/issues/344)) ([de6fc2e](https://github.com/onlooker-community/ecosystem/commit/de6fc2eaed0dfc6ffb44665f4093d17f1ddc4408))

## [0.60.5](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.60.4...ecosystem-v0.60.5) (2026-09-19)


### Bug Fixes

* **hook-health:** see the runs that die without a trap :footprints: ([#341](https://github.com/onlooker-community/ecosystem/issues/341)) ([92a1a59](https://github.com/onlooker-community/ecosystem/commit/92a1a59d26e571dd13698125346c9144766c23b6))
* **hook-health:** stop reading a killed hook as a healthy one :mag: ([#343](https://github.com/onlooker-community/ecosystem/issues/343)) ([6dfaaaf](https://github.com/onlooker-community/ecosystem/commit/6dfaaafe82c91e47606631f0675bba42f30b4230))

## [0.60.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.60.3...ecosystem-v0.60.4) (2026-09-18)


### Bug Fixes

* **cartographer:** stop --max-tokens killing every LLM phase :relieved: ([#337](https://github.com/onlooker-community/ecosystem/issues/337)) ([3c031ac](https://github.com/onlooker-community/ecosystem/commit/3c031ac317cb6379624b1deee67e19c5ddb3bf3c))

## [0.60.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.60.2...ecosystem-v0.60.3) (2026-09-18)


### Bug Fixes

* **librarian:** stop SessionEnd dying at the 1500ms deadline :zap: ([#338](https://github.com/onlooker-community/ecosystem/issues/338)) ([0d0ab06](https://github.com/onlooker-community/ecosystem/commit/0d0ab06bff3114ace0599a008221efd041328a7d))

## [0.60.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.60.1...ecosystem-v0.60.2) (2026-09-18)


### Bug Fixes

* **cartographer:** stop a stale lock wedging every future audit :unlock: ([#335](https://github.com/onlooker-community/ecosystem/issues/335)) ([7fa5129](https://github.com/onlooker-community/ecosystem/commit/7fa512920ba08b67fa4326ba07a4985eab4c9923))

## [0.60.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.60.0...ecosystem-v0.60.1) (2026-09-17)


### Bug Fixes

* **watch-unmatched:** land the review fixes that missed the merge :bug: ([#333](https://github.com/onlooker-community/ecosystem/issues/333)) ([94b1925](https://github.com/onlooker-community/ecosystem/commit/94b1925f5c06aacdd8d487b113183be4d484fd06))

## [0.60.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.59.0...ecosystem-v0.60.0) (2026-09-16)


### Features

* **watch-unmatched:** tell an idle plugin from a dead one :mag: ([#331](https://github.com/onlooker-community/ecosystem/issues/331)) ([cfc921b](https://github.com/onlooker-community/ecosystem/commit/cfc921b0dbe0e422310426b7c060615132e568b1))

## [0.59.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.58.1...ecosystem-v0.59.0) (2026-09-15)


### Features

* **plugins:** emit the decisions the schema can now express :satellite: ([#329](https://github.com/onlooker-community/ecosystem/issues/329)) ([675ebde](https://github.com/onlooker-community/ecosystem/commit/675ebde1707150d892a52e3612cd993d80681f56))

## [0.58.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.58.0...ecosystem-v0.58.1) (2026-09-13)


### Bug Fixes

* **config:** resolve settings roots in the loader, not at call sites :compass: ([#327](https://github.com/onlooker-community/ecosystem/issues/327)) ([50c5687](https://github.com/onlooker-community/ecosystem/commit/50c56873299401296a6ba6436adba3d56477f331))

## [0.58.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.57.1...ecosystem-v0.58.0) (2026-09-12)


### Features

* **archivist:** mine commits, so the lesson pipeline has an input :pick: ([#324](https://github.com/onlooker-community/ecosystem/issues/324)) ([616f437](https://github.com/onlooker-community/ecosystem/commit/616f4379fcff444d0685d05d4de8b0acfb81b9f0))

## [0.57.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.57.0...ecosystem-v0.57.1) (2026-09-12)


### Performance Improvements

* **tests:** run bats across files in parallel :zap: ([#322](https://github.com/onlooker-community/ecosystem/issues/322)) ([dfecd98](https://github.com/onlooker-community/ecosystem/commit/dfecd98cd0d281a930ab235dd8b46a0a62c2cd8b))

## [0.57.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.56.0...ecosystem-v0.57.0) (2026-09-12)


### Features

* **ecosystem:** warn at session start when plugin pins go stale :bell: ([#320](https://github.com/onlooker-community/ecosystem/issues/320)) ([118a78b](https://github.com/onlooker-community/ecosystem/commit/118a78b4b42852be894e8929eaac81d4915e4667))

## [0.56.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.55.0...ecosystem-v0.56.0) (2026-09-12)


### Features

* **ecosystem:** plumbing for a stale plugin pin warning :bell: ([#318](https://github.com/onlooker-community/ecosystem/issues/318)) ([9bd5a3f](https://github.com/onlooker-community/ecosystem/commit/9bd5a3f949d2e95c7e22a67c8752396f60660f33))

## [0.55.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.54.4...ecosystem-v0.55.0) (2026-09-12)


### Features

* **lint:** teach the install check to ask whether a plugin is current :mag: ([#316](https://github.com/onlooker-community/ecosystem/issues/316)) ([4d78100](https://github.com/onlooker-community/ecosystem/commit/4d781007a6c800dfa217ac0623f88f8404ac3537))

## [0.54.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.54.3...ecosystem-v0.54.4) (2026-09-11)


### Bug Fixes

* **librarian:** let the suite see the drop reasons it could not assert on :key: ([#314](https://github.com/onlooker-community/ecosystem/issues/314)) ([5307327](https://github.com/onlooker-community/ecosystem/commit/5307327109c912692b0e5b0e750c29c63b1cd36f))

## [0.54.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.54.2...ecosystem-v0.54.3) (2026-09-11)


### Bug Fixes

* **librarian:** stop an empty allowlist from posing as a verdict :mag: ([#313](https://github.com/onlooker-community/ecosystem/issues/313)) ([56057f9](https://github.com/onlooker-community/ecosystem/commit/56057f9c8f39d191711e2c57d11dfa9b105b26bd))
* **scribe:** let the intent extractor actually reach the model :relieved: ([#311](https://github.com/onlooker-community/ecosystem/issues/311)) ([cc206b0](https://github.com/onlooker-community/ecosystem/commit/cc206b0eae3e64bb1a7d8a2cc5e5a257c745b0b6))

## [0.54.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.54.1...ecosystem-v0.54.2) (2026-09-10)


### Bug Fixes

* **ecosystem:** let each hook keep its own name in the health log :mag: ([#309](https://github.com/onlooker-community/ecosystem/issues/309)) ([de701bf](https://github.com/onlooker-community/ecosystem/commit/de701bf958134709d0884aef018619c685b227de))

## [0.54.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.54.0...ecosystem-v0.54.1) (2026-09-09)


### Bug Fixes

* **compass:** stop the gate stranding the session it guards :relieved: ([#307](https://github.com/onlooker-community/ecosystem/issues/307)) ([ee5b80d](https://github.com/onlooker-community/ecosystem/commit/ee5b80df93ed9c9e50274c19d8dcdbe228c46fc6))

## [0.54.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.53.3...ecosystem-v0.54.0) (2026-09-08)


### Features

* **ecosystem:** stamp the plugin version each session actually runs :mag: ([#305](https://github.com/onlooker-community/ecosystem/issues/305)) ([d58361d](https://github.com/onlooker-community/ecosystem/commit/d58361dbd22909d683087e1a0dde1d644cff6e42))

## [0.53.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.53.2...ecosystem-v0.53.3) (2026-09-07)


### Bug Fixes

* **echo:** one edit, one verdict across sessions :busts_in_silhouette: ([#303](https://github.com/onlooker-community/ecosystem/issues/303)) ([7119221](https://github.com/onlooker-community/ecosystem/commit/71192217f61276bebc1c2d9496077c5fae170f0f))

## [0.53.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.53.1...ecosystem-v0.53.2) (2026-09-07)


### Bug Fixes

* **lineage:** describe the checkout, not the session, when watching for edits :busts_in_silhouette: ([#300](https://github.com/onlooker-community/ecosystem/issues/300)) ([5de1385](https://github.com/onlooker-community/ecosystem/commit/5de138565da0f2632d2a636ea21a4413595c5794))

## [0.53.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.53.0...ecosystem-v0.53.1) (2026-09-07)


### Bug Fixes

* **echo:** score a prompt file once, not on every Stop until it is committed :mute: ([#298](https://github.com/onlooker-community/ecosystem/issues/298)) ([67dc26c](https://github.com/onlooker-community/ecosystem/commit/67dc26ceee741bd751f300c1bd14a524deee7f72))

## [0.53.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.52.2...ecosystem-v0.53.0) (2026-09-07)


### Features

* **librarian:** report the nothing-new bail as a skip :label: ([#295](https://github.com/onlooker-community/ecosystem/issues/295)) ([e16d567](https://github.com/onlooker-community/ecosystem/commit/e16d567af9050b02c69f5e1f9d28332fa1bb2239))


### Bug Fixes

* **schema:** account for the type the 2.18.0 release added :triangular_flag_on_post: ([#297](https://github.com/onlooker-community/ecosystem/issues/297)) ([f9a37cc](https://github.com/onlooker-community/ecosystem/commit/f9a37cc370cd0f34b71821b0c19a6f89b7e3be78))

## [0.52.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.52.1...ecosystem-v0.52.2) (2026-09-07)


### Bug Fixes

* **tests:** make negative assertions actually able to fail :lock_with_ink_pen: ([#293](https://github.com/onlooker-community/ecosystem/issues/293)) ([f7741f0](https://github.com/onlooker-community/ecosystem/commit/f7741f03887fd341c6a141362018eda8e5c2206d))

## [0.52.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.52.0...ecosystem-v0.52.1) (2026-09-07)


### Bug Fixes

* **inspector:** find the linter even when the session did not activate mise :mag_right: ([#291](https://github.com/onlooker-community/ecosystem/issues/291)) ([18b70ec](https://github.com/onlooker-community/ecosystem/commit/18b70ecc38f891682d47b197c3120c10d400a6f2))

## [0.52.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.51.0...ecosystem-v0.52.0) (2026-09-07)


### Features

* **hook-health:** let a record say which vendored copy wrote it :fingerprint: ([#290](https://github.com/onlooker-community/ecosystem/issues/290)) ([37bdbe5](https://github.com/onlooker-community/ecosystem/commit/37bdbe55ec5a01ece82c34dfc8ee95a6c2eda64b))


### Bug Fixes

* **cartographer:** let the audit hold its own lock :lock: ([#288](https://github.com/onlooker-community/ecosystem/issues/288)) ([1d3a64d](https://github.com/onlooker-community/ecosystem/commit/1d3a64d03a4f9a4a0f7f95fe192c85cf0f065cd4))

## [0.51.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.50.0...ecosystem-v0.51.0) (2026-09-07)


### Features

* **lint:** tell a plugin that never ran from one that ran and said nothing :satellite: ([#286](https://github.com/onlooker-community/ecosystem/issues/286)) ([32c1f0c](https://github.com/onlooker-community/ecosystem/commit/32c1f0c2dc1c4632316fb96918045d47f4a3817c))

## [0.50.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.49.11...ecosystem-v0.50.0) (2026-09-07)


### Features

* **inspector:** report how long deciding to skip took :stopwatch: ([#284](https://github.com/onlooker-community/ecosystem/issues/284)) ([2ee9f76](https://github.com/onlooker-community/ecosystem/commit/2ee9f76147dc32d94249c2af2b4bc5db238e3d73))

## [0.49.11](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.49.10...ecosystem-v0.49.11) (2026-09-06)


### Performance Improvements

* **inspector:** read the payload once instead of four times :leaves: ([#282](https://github.com/onlooker-community/ecosystem/issues/282)) ([a54a92b](https://github.com/onlooker-community/ecosystem/commit/a54a92be601604083e197a73192b392d1bab9b18))

## [0.49.10](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.49.9...ecosystem-v0.49.10) (2026-09-06)


### Bug Fixes

* **hooks:** follow what a hook execs, not just what it sources :mag: ([#280](https://github.com/onlooker-community/ecosystem/issues/280)) ([dd3145c](https://github.com/onlooker-community/ecosystem/commit/dd3145cf5c06b1b26454d3bf8c164d12d07fa6f0))

## [0.49.9](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.49.8...ecosystem-v0.49.9) (2026-09-06)


### Bug Fixes

* **emit:** default the sink instead of falling silent :loud_sound: ([#278](https://github.com/onlooker-community/ecosystem/issues/278)) ([1f4c0f9](https://github.com/onlooker-community/ecosystem/commit/1f4c0f9849a03ea610ebba5718ab986cb122246e))

## [0.49.8](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.49.7...ecosystem-v0.49.8) (2026-09-06)


### Bug Fixes

* **events:** emit through the newest ecosystem, not the first one listed :satellite: ([#276](https://github.com/onlooker-community/ecosystem/issues/276)) ([1b3541c](https://github.com/onlooker-community/ecosystem/commit/1b3541c8bbeaf9c00a992ee339e2a726fa9e087c))

## [0.49.7](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.49.6...ecosystem-v0.49.7) (2026-09-06)


### Bug Fixes

* **archivist:** validate paths against the tree they came from, and emit through the current substrate :card_index_dividers: ([#271](https://github.com/onlooker-community/ecosystem/issues/271)) ([d3f2d39](https://github.com/onlooker-community/ecosystem/commit/d3f2d39bf98538071a2800c6f63425f5f71d4a6d))
* **scribe:** file the document in the tree that earned it :file_folder: ([#270](https://github.com/onlooker-community/ecosystem/issues/270)) ([4b7f2d5](https://github.com/onlooker-community/ecosystem/commit/4b7f2d530294003ca300e22f6547b0daae93e841))

## [0.49.6](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.49.5...ecosystem-v0.49.6) (2026-09-06)


### Bug Fixes

* **echo:** watch the tree the session worked in, and grade the right copy :eyes: ([#268](https://github.com/onlooker-community/ecosystem/issues/268)) ([e6650bb](https://github.com/onlooker-community/ecosystem/commit/e6650bb98301a865477dbc88288f3ecb008dc4f6))

## [0.49.5](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.49.4...ecosystem-v0.49.5) (2026-09-06)


### Bug Fixes

* **tribunal:** make the Stop gate safe to turn back on :unlock: ([#266](https://github.com/onlooker-community/ecosystem/issues/266)) ([ca6882d](https://github.com/onlooker-community/ecosystem/commit/ca6882d6149fb52a1aee26400edae558172f76b0))

## [0.49.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.49.3...ecosystem-v0.49.4) (2026-09-06)


### Bug Fixes

* **lineage:** record the tree you are working in, not the one you branched from :relieved: ([#263](https://github.com/onlooker-community/ecosystem/issues/263)) ([e5ecb30](https://github.com/onlooker-community/ecosystem/commit/e5ecb304a077fb9e990cce584935c2e68dfc22d5))

## [0.49.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.49.2...ecosystem-v0.49.3) (2026-09-06)


### Bug Fixes

* **emit:** stop doubling the path that silenced three plugins :relieved: ([#261](https://github.com/onlooker-community/ecosystem/issues/261)) ([ae9c6a8](https://github.com/onlooker-community/ecosystem/commit/ae9c6a8aca309737e03028d1182cf2d4dcf39acb))

## [0.49.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.49.1...ecosystem-v0.49.2) (2026-09-06)


### Bug Fixes

* **dogfood:** stop paying for a gate we cannot turn off :mute: ([#259](https://github.com/onlooker-community/ecosystem/issues/259)) ([34b690a](https://github.com/onlooker-community/ecosystem/commit/34b690a0ba933c7ba9d92f311c3b3b55e0265cd9))

## [0.49.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.49.0...ecosystem-v0.49.1) (2026-09-05)


### Bug Fixes

* **dogfood:** enable only the plugins this repo actually installs :broom: ([#256](https://github.com/onlooker-community/ecosystem/issues/256)) ([1bfd10d](https://github.com/onlooker-community/ecosystem/commit/1bfd10d6eba0e649b62aca732852f894c329ca0e))

## [0.49.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.48.0...ecosystem-v0.49.0) (2026-09-05)


### Features

* **lint:** catch plugins enabled in settings but never installed :mag: ([#253](https://github.com/onlooker-community/ecosystem/issues/253)) ([165de74](https://github.com/onlooker-community/ecosystem/commit/165de741de6317ade549c01fcd9e428ae627074a))
* **scripts:** track the hook rollup and stop it reporting bad data :bar_chart: ([#255](https://github.com/onlooker-community/ecosystem/issues/255)) ([3ee85ba](https://github.com/onlooker-community/ecosystem/commit/3ee85ba215b823afad558a3c6c92ed264c710849))


### Bug Fixes

* **hooks:** attribute nested sessions to their own id :straight_ruler: ([#252](https://github.com/onlooker-community/ecosystem/issues/252)) ([74b34ec](https://github.com/onlooker-community/ecosystem/commit/74b34ecdc038d1e90b7a236077601ea1b6ec9ee8))

## [0.48.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.47.10...ecosystem-v0.48.0) (2026-09-05)


### Features

* **lint:** catch plugins enabled in settings but never installed :mag: ([#250](https://github.com/onlooker-community/ecosystem/issues/250)) ([ec6db40](https://github.com/onlooker-community/ecosystem/commit/ec6db409ad12e8c54e8771d2f423d1214a93e5de))

## [0.47.10](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.47.9...ecosystem-v0.47.10) (2026-09-04)


### Performance Improvements

* **assayer:** stop blocking every turn on a 60s-ceiling claim extraction :hourglass: ([#248](https://github.com/onlooker-community/ecosystem/issues/248)) ([b441811](https://github.com/onlooker-community/ecosystem/commit/b44181166407fb4af7ea4613ae26ec723bba44a9))

## [0.47.9](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.47.8...ecosystem-v0.47.9) (2026-09-03)


### Performance Improvements

* **counsel:** stop blocking SessionStart on a 90s LLM call :hourglass: ([#246](https://github.com/onlooker-community/ecosystem/issues/246)) ([ef55fd9](https://github.com/onlooker-community/ecosystem/commit/ef55fd944774987305547ca433d847acfc28d52c))

## [0.47.8](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.47.7...ecosystem-v0.47.8) (2026-09-03)


### Bug Fixes

* **hooks:** make the claude re-entrancy guard a rule, not a habit :repeat: ([#244](https://github.com/onlooker-community/ecosystem/issues/244)) ([e75fe74](https://github.com/onlooker-community/ecosystem/commit/e75fe74d4006b5adb4bdcdebbd3a397c49684a9c))

## [0.47.7](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.47.6...ecosystem-v0.47.7) (2026-09-03)


### Bug Fixes

* **tribunal:** stop the Stop gate from judging its own judge :see_no_evil: ([#242](https://github.com/onlooker-community/ecosystem/issues/242)) ([ed9974e](https://github.com/onlooker-community/ecosystem/commit/ed9974e88e2d83a3eeefb7561374b7d2f13ce3a6))

## [0.47.6](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.47.5...ecosystem-v0.47.6) (2026-09-03)


### Bug Fixes

* **defaults:** ship path defaults that match repos other than this one :broom: ([#241](https://github.com/onlooker-community/ecosystem/issues/241)) ([aa44b98](https://github.com/onlooker-community/ecosystem/commit/aa44b98b320ab88208481b094f8f8032921fdd71))


### Performance Improvements

* **clock:** stop paying python3 to ask what time it is :zap: ([#239](https://github.com/onlooker-community/ecosystem/issues/239)) ([2be081c](https://github.com/onlooker-community/ecosystem/commit/2be081c36ac7dd907ca55ce49bba51764aeb4396))

## [0.47.5](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.47.4...ecosystem-v0.47.5) (2026-09-03)


### Bug Fixes

* **config:** honor CLAUDE_CONFIG_DIR for user settings :mag: ([#237](https://github.com/onlooker-community/ecosystem/issues/237)) ([057a40d](https://github.com/onlooker-community/ecosystem/commit/057a40d65d221dadef9d6fda235c87e032375235))
* **memory:** stop eval-expanding a path a cloned repo can set :lock: ([#236](https://github.com/onlooker-community/ecosystem/issues/236)) ([c5b238f](https://github.com/onlooker-community/ecosystem/commit/c5b238fb58e43fb8f350649d27c1fc1f6fcb4d89))

## [0.47.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.47.3...ecosystem-v0.47.4) (2026-09-02)


### Bug Fixes

* **lock:** break the abandoned locks reclamation was built for :relieved: ([#233](https://github.com/onlooker-community/ecosystem/issues/233)) ([887e227](https://github.com/onlooker-community/ecosystem/commit/887e227c7f68c379e1ade239e9e9e322e7b2ce35))

## [0.47.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.47.2...ecosystem-v0.47.3) (2026-09-02)


### Performance Improvements

* **lineage:** stop re-parsing the same payload ten times :zap: ([#231](https://github.com/onlooker-community/ecosystem/issues/231)) ([036c43f](https://github.com/onlooker-community/ecosystem/commit/036c43fe1d475ae1a7f2b42d7ba058bc39084b79))

## [0.47.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.47.1...ecosystem-v0.47.2) (2026-09-01)


### Performance Improvements

* **emitter:** stop loading ajv on every event in production :zap: ([#229](https://github.com/onlooker-community/ecosystem/issues/229)) ([c166960](https://github.com/onlooker-community/ecosystem/commit/c1669607ed1d011855005101a6cb9054e597e444))

## [0.47.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.47.0...ecosystem-v0.47.1) (2026-09-01)


### Bug Fixes

* **lineage:** close two silent provenance gaps :bug: ([#227](https://github.com/onlooker-community/ecosystem/issues/227)) ([32bde03](https://github.com/onlooker-community/ecosystem/commit/32bde034bbb70d5f85120abceea2cfa337526d12))

## [0.47.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.46.0...ecosystem-v0.47.0) (2026-09-01)


### Features

* **lineage:** record the edits made through the shell :satellite: ([#225](https://github.com/onlooker-community/ecosystem/issues/225)) ([8c12231](https://github.com/onlooker-community/ecosystem/commit/8c12231f27d792a411a1933197b05302c910c28f))

## [0.46.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.45.3...ecosystem-v0.46.0) (2026-08-30)


### Features

* **storage:** bound the onlooker store and reclaim 255MB of block waste :broom: ([#223](https://github.com/onlooker-community/ecosystem/issues/223)) ([2dc3f53](https://github.com/onlooker-community/ecosystem/commit/2dc3f53f5c10ed4fd861e0d456a1db197819c277))

## [0.45.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.45.2...ecosystem-v0.45.3) (2026-08-30)


### Bug Fixes

* **memory-recall:** read the memory store Claude Code actually writes :open_file_folder: ([#220](https://github.com/onlooker-community/ecosystem/issues/220)) ([7dc0a83](https://github.com/onlooker-community/ecosystem/commit/7dc0a8325f51fe23abe4927796f857289cdce256))

## [0.45.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.45.1...ecosystem-v0.45.2) (2026-08-30)


### Bug Fixes

* **hook-health:** register before sourcing so spans are comparable :straight_ruler: ([#217](https://github.com/onlooker-community/ecosystem/issues/217)) ([20e620a](https://github.com/onlooker-community/ecosystem/commit/20e620a0aacf018993130e05749e8b4e6199726c))

## [0.45.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.45.0...ecosystem-v0.45.1) (2026-08-30)


### Bug Fixes

* **hook-health:** make duration_ms mean what it claims :straight_ruler: ([#215](https://github.com/onlooker-community/ecosystem/issues/215)) ([0db5750](https://github.com/onlooker-community/ecosystem/commit/0db57505a8beb1fee915457875ed45018de0ec40))

## [0.45.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.44.2...ecosystem-v0.45.0) (2026-08-29)


### Features

* **hook-health:** measure latency for every plugin hook :bar_chart: ([#213](https://github.com/onlooker-community/ecosystem/issues/213)) ([afcc9ff](https://github.com/onlooker-community/ecosystem/commit/afcc9ffebb206a78330f03a17f82b20198873c37))

## [0.44.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.44.1...ecosystem-v0.44.2) (2026-08-29)


### Bug Fixes

* **gates:** emit the documented permissionDecision deny shape :shield: ([#211](https://github.com/onlooker-community/ecosystem/issues/211)) ([c68e758](https://github.com/onlooker-community/ecosystem/commit/c68e758c48fbfe1359435ef7143724e3686968e2))

## [0.44.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.44.0...ecosystem-v0.44.1) (2026-08-29)


### Bug Fixes

* **plugins:** vendor config-loader.sh into every plugin :relieved: ([#209](https://github.com/onlooker-community/ecosystem/issues/209)) ([b23c291](https://github.com/onlooker-community/ecosystem/commit/b23c291a1283324171a6fd414a2ecc7b3e766eb4))

## [0.44.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.43.7...ecosystem-v0.44.0) (2026-08-23)


### Features

* **librarian:** let lessons status close the judge walk :abacus: ([#205](https://github.com/onlooker-community/ecosystem/issues/205)) ([8da1cd7](https://github.com/onlooker-community/ecosystem/commit/8da1cd72a7e564aae44750efaa1e59f1ecd59641))

## [0.43.7](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.43.6...ecosystem-v0.43.7) (2026-08-23)


### Bug Fixes

* **cartographer:** drop a typeless finding instead of hashing it as "unknown" :broom: ([#203](https://github.com/onlooker-community/ecosystem/issues/203)) ([a949d5d](https://github.com/onlooker-community/ecosystem/commit/a949d5d43f3ae3515ac6278b35d1be5cc468cb0e))

## [0.43.6](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.43.5...ecosystem-v0.43.6) (2026-08-22)


### Bug Fixes

* **events:** drop safe_emit's hand-built envelope fallback :broom: ([#202](https://github.com/onlooker-community/ecosystem/issues/202)) ([bad684a](https://github.com/onlooker-community/ecosystem/commit/bad684a4f7c535d72f91ed2b1d4928a4dd9a10e8))
* **inspector:** canonicalize the file and repo root the same way :mag: ([0f850e9](https://github.com/onlooker-community/ecosystem/commit/0f850e92d7e620e4d7e06f512ef81efe4255f316))

## [0.43.5](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.43.4...ecosystem-v0.43.5) (2026-08-22)


### Bug Fixes

* **config:** let every config lib find the loader from its own path :broom: ([#198](https://github.com/onlooker-community/ecosystem/issues/198)) ([249fe41](https://github.com/onlooker-community/ecosystem/commit/249fe41bf191db48239c2028ba77a10b3dcb03af))
* **librarian:** key the declined-ledger guard on the proposal, not the artifact :bug: ([#199](https://github.com/onlooker-community/ecosystem/issues/199)) ([47a195d](https://github.com/onlooker-community/ecosystem/commit/47a195da98a3a565018c35e9e5c6dde2405520de))

## [0.43.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.43.3...ecosystem-v0.43.4) (2026-08-22)


### Bug Fixes

* **events:** route prompt_rule emission through the canonical emitter :relieved: ([#196](https://github.com/onlooker-community/ecosystem/issues/196)) ([c233bfa](https://github.com/onlooker-community/ecosystem/commit/c233bfa466cf400e767f4673e0143081618314a7))

## [0.43.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.43.2...ecosystem-v0.43.3) (2026-08-22)


### Bug Fixes

* **ci:** fence bd-managed blocks against lint churn :relieved: ([#194](https://github.com/onlooker-community/ecosystem/issues/194)) ([e09fcb6](https://github.com/onlooker-community/ecosystem/commit/e09fcb6836645999feb831a7494236d4a54ed318))

## [0.43.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.43.1...ecosystem-v0.43.2) (2026-08-21)


### Bug Fixes

* **ci:** shellcheck every tracked script, not a stale list :broom: ([#190](https://github.com/onlooker-community/ecosystem/issues/190)) ([841a37c](https://github.com/onlooker-community/ecosystem/commit/841a37cfa2c8a0eb2ff540f67b4b5a10eb4ed161))

## [0.43.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.43.0...ecosystem-v0.43.1) (2026-08-20)


### Bug Fixes

* **release:** upgrade npm so trusted publishing runs :relieved: ([#188](https://github.com/onlooker-community/ecosystem/issues/188)) ([caf6dfd](https://github.com/onlooker-community/ecosystem/commit/caf6dfddc3d906708538c258755d9bd8297970c1))

## [0.43.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.42.2...ecosystem-v0.43.0) (2026-08-19)


### Features

* **cartographer:** announce a finding when its drift is gone :wave: ([#186](https://github.com/onlooker-community/ecosystem/issues/186)) ([f2b57f6](https://github.com/onlooker-community/ecosystem/commit/f2b57f67b3e09f7ec624bce0bb4a306c4e20df8b))

## [0.42.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.42.1...ecosystem-v0.42.2) (2026-08-19)


### Bug Fixes

* **release:** publish with provenance so npm stops refusing us :unlock: ([#184](https://github.com/onlooker-community/ecosystem/issues/184)) ([0921118](https://github.com/onlooker-community/ecosystem/commit/0921118401a4c165ba07471a5d573dbe21a35119))

## [0.42.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.42.0...ecosystem-v0.42.1) (2026-08-19)


### Bug Fixes

* **cartographer:** refuse a typeless finding out loud :loudspeaker: ([#182](https://github.com/onlooker-community/ecosystem/issues/182)) ([35ee0af](https://github.com/onlooker-community/ecosystem/commit/35ee0af055fd360a70a77d6ef036bbeb91dcc945))

## [0.42.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.41.3...ecosystem-v0.42.0) (2026-08-18)


### Features

* **cartographer:** narrow an audit by finding type or subtree :mag: ([#177](https://github.com/onlooker-community/ecosystem/issues/177)) ([94764df](https://github.com/onlooker-community/ecosystem/commit/94764dfc8386521a06c8234bc506cb51a667588d))


### Bug Fixes

* **librarian:** put budget skips on the bus at last :satellite: ([#180](https://github.com/onlooker-community/ecosystem/issues/180)) ([bc91749](https://github.com/onlooker-community/ecosystem/commit/bc917495dab053cba825ea28ccdd1993fdacb3e9))
* **librarian:** stop stage 5 from holding a session open :hourglass: ([#178](https://github.com/onlooker-community/ecosystem/issues/178)) ([4f12a1e](https://github.com/onlooker-community/ecosystem/commit/4f12a1ee25300e0dc372542814e0922df5dbd335))

## [0.41.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.41.2...ecosystem-v0.41.3) (2026-08-17)


### Bug Fixes

* **cartographer:** make the audit read the settings you gave it :gear: ([#174](https://github.com/onlooker-community/ecosystem/issues/174)) ([dc57731](https://github.com/onlooker-community/ecosystem/commit/dc5773165fe561f77e87101ed1fbe6e13bb34c34))
* **release:** drop git config --global and switch to GITHUB_TOKEN with id-token:write ([#175](https://github.com/onlooker-community/ecosystem/issues/175)) ([b70668b](https://github.com/onlooker-community/ecosystem/commit/b70668b90cff7d33e012363ede673b0c3e9da29f))

## [0.41.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.41.1...ecosystem-v0.41.2) (2026-08-17)


### Bug Fixes

* **cartographer:** let a finding you fixed finally go away :wastebasket: ([#172](https://github.com/onlooker-community/ecosystem/issues/172)) ([c8fdcf4](https://github.com/onlooker-community/ecosystem/commit/c8fdcf40b711b68ee5d90e2c4b6408ea38926900))

## [0.41.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.41.0...ecosystem-v0.41.1) (2026-08-17)


### Bug Fixes

* **cartographer:** put its events on the bus for the first time :mega: ([#170](https://github.com/onlooker-community/ecosystem/issues/170)) ([91be8d2](https://github.com/onlooker-community/ecosystem/commit/91be8d2c9f171006db12842f3e582d001f9d4e27))

## [0.41.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.40.8...ecosystem-v0.41.0) (2026-08-16)


### Features

* **cartographer:** detect what no instruction file mentions :eyes: ([#168](https://github.com/onlooker-community/ecosystem/issues/168)) ([31efb7b](https://github.com/onlooker-community/ecosystem/commit/31efb7b035665d5a49a37c1e1af21f519850f7bd))

## [0.40.8](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.40.7...ecosystem-v0.40.8) (2026-08-16)


### Bug Fixes

* **tribunal:** let every blocking arm name the floor it tripped over :label: ([#166](https://github.com/onlooker-community/ecosystem/issues/166)) ([1819b5f](https://github.com/onlooker-community/ecosystem/commit/1819b5f7ad0348584bcb0e72e28c9af153ba3a4d))

## [0.40.7](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.40.6...ecosystem-v0.40.7) (2026-08-16)


### Bug Fixes

* **tribunal:** stop a low criterion from hiding why the panel failed :arrows_counterclockwise: ([#164](https://github.com/onlooker-community/ecosystem/issues/164)) ([a3ec128](https://github.com/onlooker-community/ecosystem/commit/a3ec128f1e2e723e02396580b9ffbcff26f0787f))

## [0.40.6](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.40.5...ecosystem-v0.40.6) (2026-08-16)


### Bug Fixes

* **tribunal:** a floor you cannot read is a floor you cannot clear :lock: ([#162](https://github.com/onlooker-community/ecosystem/issues/162)) ([4ff2ec0](https://github.com/onlooker-community/ecosystem/commit/4ff2ec0f772af51ad4b5ea631ae2d3c68d229499))

## [0.40.5](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.40.4...ecosystem-v0.40.5) (2026-08-16)


### Bug Fixes

* **tribunal:** refuse a score that is not on the scale it claims :straight_ruler: ([#160](https://github.com/onlooker-community/ecosystem/issues/160)) ([bab2855](https://github.com/onlooker-community/ecosystem/commit/bab28558a68402c1dd67623f469467fd99302ba6))

## [0.40.4](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.40.3...ecosystem-v0.40.4) (2026-08-16)


### Bug Fixes

* **tribunal:** stop a verdict nobody scored from voting to approve :no_entry: ([#158](https://github.com/onlooker-community/ecosystem/issues/158)) ([1d6c2dc](https://github.com/onlooker-community/ecosystem/commit/1d6c2dc9c8f5833891732dc7e6637c496ba81f6f))

## [0.40.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.40.2...ecosystem-v0.40.3) (2026-08-15)


### Bug Fixes

* **librarian:** make proposals the sole dedup source, and say so :broom: ([#156](https://github.com/onlooker-community/ecosystem/issues/156)) ([729d9ea](https://github.com/onlooker-community/ecosystem/commit/729d9ea3e328c2734712cfc5adf556c6798334aa))

## [0.40.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.40.1...ecosystem-v0.40.2) (2026-08-15)


### Bug Fixes

* **tribunal:** drop scoreless verdicts instead of averaging them in :bug: ([#154](https://github.com/onlooker-community/ecosystem/issues/154)) ([f546757](https://github.com/onlooker-community/ecosystem/commit/f5467574f08094b0369f0bd699983cb41ded2cc3))

## [0.40.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.40.0...ecosystem-v0.40.1) (2026-08-15)


### Bug Fixes

* **tribunal:** close two ways a criterion floor could still be escaped :relieved: ([#152](https://github.com/onlooker-community/ecosystem/issues/152)) ([5b2ddee](https://github.com/onlooker-community/ecosystem/commit/5b2ddee8a787ba0f3e8656a6522b12f348f74859))

## [0.40.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.39.1...ecosystem-v0.40.0) (2026-08-15)


### Features

* **tribunal,librarian:** make rubric weights and min_pass floors real :straight_ruler: ([#150](https://github.com/onlooker-community/ecosystem/issues/150)) ([f8f8e28](https://github.com/onlooker-community/ecosystem/commit/f8f8e28b60f6d13d5a2a54e26ca284137b77f99a))

## [0.39.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.39.0...ecosystem-v0.39.1) (2026-08-14)


### Bug Fixes

* **librarian:** close four follow-up defects from the promotion epic :broom: ([#148](https://github.com/onlooker-community/ecosystem/issues/148)) ([895df74](https://github.com/onlooker-community/ecosystem/commit/895df7430fa8ba75976d38964d061c21bff785d3))

## [0.39.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.38.0...ecosystem-v0.39.0) (2026-08-13)


### Features

* **librarian:** land judged lessons in the approved pool :package: ([#146](https://github.com/onlooker-community/ecosystem/issues/146)) ([f7adc72](https://github.com/onlooker-community/ecosystem/commit/f7adc7263a985d4cb7695b46d6f9dbab77dce587))

## [0.38.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.37.0...ecosystem-v0.38.0) (2026-08-13)


### Features

* **librarian:** derive an author identity that cannot be linked across scopes :closed_lock_with_key: ([#144](https://github.com/onlooker-community/ecosystem/issues/144)) ([29b3042](https://github.com/onlooker-community/ecosystem/commit/29b3042ef6cd6e7582206cfea6fcf37ebe661021))

## [0.37.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.36.0...ecosystem-v0.37.0) (2026-08-12)


### Features

* **librarian:** judge lessons before they leave the machine :balance_scale: ([#142](https://github.com/onlooker-community/ecosystem/issues/142)) ([a877527](https://github.com/onlooker-community/ecosystem/commit/a87752714961613b6b2bb768239c666f78d950f8))

## [0.36.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.35.0...ecosystem-v0.36.0) (2026-08-11)


### Features

* **librarian:** let a human take back a lesson confirmation :leftwards_arrow_with_hook: ([#139](https://github.com/onlooker-community/ecosystem/issues/139)) ([a4c4ac8](https://github.com/onlooker-community/ecosystem/commit/a4c4ac8ed5b79f5596f4e22abd1d23a8b0d3e834))

## [0.35.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.34.1...ecosystem-v0.35.0) (2026-08-11)


### Features

* **librarian:** let a human decide what leaves the machine :raised_hand: ([#137](https://github.com/onlooker-community/ecosystem/issues/137)) ([16d7673](https://github.com/onlooker-community/ecosystem/commit/16d76734833aee9c8818f84c1c1f704be4cdfc33))

## [0.34.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.34.0...ecosystem-v0.34.1) (2026-08-10)


### Bug Fixes

* make the local bats suite tell the truth :mag: ([#135](https://github.com/onlooker-community/ecosystem/issues/135)) ([f0763e0](https://github.com/onlooker-community/ecosystem/commit/f0763e09f3caf2d39c89f28befd12567af0af845))

## [0.34.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.33.1...ecosystem-v0.34.0) (2026-08-09)


### Features

* **librarian:** transform artifacts into shareable lesson candidates :microscope: ([#132](https://github.com/onlooker-community/ecosystem/issues/132)) ([48adbc7](https://github.com/onlooker-community/ecosystem/commit/48adbc7ec572b96b47f1be5f92810088c98702c6))

## [0.33.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.33.0...ecosystem-v0.33.1) (2026-08-02)


### Bug Fixes

* restore config convenience functions & refactor execution plugins to shared loader ([#128](https://github.com/onlooker-community/ecosystem/issues/128)) ([4b3660c](https://github.com/onlooker-community/ecosystem/commit/4b3660c5a8b234187ec1e71c37b63e6a3d305c98))

## [0.33.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.32.2...ecosystem-v0.33.0) (2026-08-02)


### Features

* **config:** add shared config loader supporting all five settings layers :sparkles: ([#123](https://github.com/onlooker-community/ecosystem/issues/123)) ([c048b76](https://github.com/onlooker-community/ecosystem/commit/c048b76bee2b39abeb7f1af77181191dd48f9cf5))


### Bug Fixes

* **hooks:** prevent SessionEnd timeouts causing breadcrumb accumulation ([#121](https://github.com/onlooker-community/ecosystem/issues/121)) ([3c7a409](https://github.com/onlooker-community/ecosystem/commit/3c7a40937aa3ea8c1db85dd0bb3fcc22589bbb49))

## [0.32.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.32.1...ecosystem-v0.32.2) (2026-08-02)


### Bug Fixes

* librarian + bursar + governor improvements ([#119](https://github.com/onlooker-community/ecosystem/issues/119)) ([d7cdab5](https://github.com/onlooker-community/ecosystem/commit/d7cdab528ea5181ea35da68fbc5ad2e5b064abea))

## [0.32.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.32.0...ecosystem-v0.32.1) (2026-08-02)


### Bug Fixes

* librarian conflict detection + bursar rollup lock timeout ([#117](https://github.com/onlooker-community/ecosystem/issues/117)) ([16180a2](https://github.com/onlooker-community/ecosystem/commit/16180a210a6f0561c09b77a2b102849f63f1e730))

## [0.32.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.31.2...ecosystem-v0.32.0) (2026-08-02)


### Features

* add configuration and hooks for agent spawn tracking ([3ef4590](https://github.com/onlooker-community/ecosystem/commit/3ef459006bbbda246604bdd1ffaf9af0a59f9740))
* add settings.json for plugin configuration ([67fbdfe](https://github.com/onlooker-community/ecosystem/commit/67fbdfe37f067a45801e7d0355c4a533b687f6b2))
* **archivist:** introduce structured session memory plugin :rocket: ([378fff3](https://github.com/onlooker-community/ecosystem/commit/378fff3c14b40644af45b1a2335992e7b0428160))
* **assayer:** introduce claim-verification plugin ([#70](https://github.com/onlooker-community/ecosystem/issues/70)) ([1d0500b](https://github.com/onlooker-community/ecosystem/commit/1d0500b64f8cd670d1cfa1ac070182d72696bdfd))
* **bursar:** introduce multi-session budget rollup plugin ([#81](https://github.com/onlooker-community/ecosystem/issues/81)) ([b11e687](https://github.com/onlooker-community/ecosystem/commit/b11e687744bab70a94025c46c4aaa58fb7ea97f4))
* **cartographer:** add proactive instruction-file audit plugin :mag: ([#35](https://github.com/onlooker-community/ecosystem/issues/35)) ([387d00a](https://github.com/onlooker-community/ecosystem/commit/387d00ad04da5aae91048254ad0526bb674ed498))
* **compass:** pre-write intent clarity gate plugin :compass: ([#47](https://github.com/onlooker-community/ecosystem/issues/47)) ([144c2ef](https://github.com/onlooker-community/ecosystem/commit/144c2ef44d28bab3dcec14a9eace7ec76470d090))
* **counsel:** add /counsel on-demand weekly-review command :rocket: ([#76](https://github.com/onlooker-community/ecosystem/issues/76)) ([8ce951c](https://github.com/onlooker-community/ecosystem/commit/8ce951cd5cb7b173f194f86c2960a31fb0d6889d))
* **counsel:** weekly observability synthesis and coaching brief :robot: ([#51](https://github.com/onlooker-community/ecosystem/issues/51)) ([6364586](https://github.com/onlooker-community/ecosystem/commit/63645863cf3a1d7bbf0353aacb9b71e4f977dd56))
* **coverage:** report node + bash coverage on every PR :sparkles: ([cb5d122](https://github.com/onlooker-community/ecosystem/commit/cb5d1221ad20e6257d66b507897dae14549a870f))
* **curator:** introduce plugin with cheap-tier checks :microscope: ([#57](https://github.com/onlooker-community/ecosystem/issues/57)) ([7f9fa18](https://github.com/onlooker-community/ecosystem/commit/7f9fa18bbde29c8b5bd1eaad185bd4c5595a3762))
* **echo:** add prompt regression detection plugin ([#32](https://github.com/onlooker-community/ecosystem/issues/32)) ([65274d4](https://github.com/onlooker-community/ecosystem/commit/65274d4d8326950d6c998ca292fed13b1b8c493b))
* **ecosystem:** emit memory.recalled at SessionStart :link: ([#62](https://github.com/onlooker-community/ecosystem/issues/62)) ([d5876f9](https://github.com/onlooker-community/ecosystem/commit/d5876f9f819165cc07d691d733662b549863b7f5))
* **governor:** resource governance and budget enforcement plugin :rocket: ([#43](https://github.com/onlooker-community/ecosystem/issues/43)) ([04e6d70](https://github.com/onlooker-community/ecosystem/commit/04e6d7051f27db752bb121d389d65b4d8ade04ad))
* **historian:** introduce SessionEnd indexing :spiral_notepad: ([#59](https://github.com/onlooker-community/ecosystem/issues/59)) ([dd6c7f6](https://github.com/onlooker-community/ecosystem/commit/dd6c7f6ea872437cab6b16de50838dfc72750c7b))
* **historian:** retrieval pipeline + ollama embedder :telescope: ([#61](https://github.com/onlooker-community/ecosystem/issues/61)) ([7eae752](https://github.com/onlooker-community/ecosystem/commit/7eae752a288c4678ab093042469f2e65d428f0d9))
* **hooks:** add PreCompact and PostCompact context compaction trackers ([#15](https://github.com/onlooker-community/ecosystem/issues/15)) ([1ec5632](https://github.com/onlooker-community/ecosystem/commit/1ec5632404676ed8b35d324b79ad71a2e9093505))
* **hooks:** add SessionStart and SessionEnd session trackers ([#10](https://github.com/onlooker-community/ecosystem/issues/10)) ([a48d680](https://github.com/onlooker-community/ecosystem/commit/a48d680dd24c98e79ef1c0401b07483ecebf9e8b))
* **hooks:** add TaskCreated and TaskCompleted task lifecycle trackers ([#21](https://github.com/onlooker-community/ecosystem/issues/21)) ([986ffa8](https://github.com/onlooker-community/ecosystem/commit/986ffa84bdd857a464ca0d556671628190ed27bc))
* **hooks:** add UserPromptSubmit turn and session duration trackers ([#12](https://github.com/onlooker-community/ecosystem/issues/12)) ([cbb7657](https://github.com/onlooker-community/ecosystem/commit/cbb7657979ed144efce506e6b487e037679b9462))
* **hooks:** add WorktreeCreate and WorktreeRemove lifecycle trackers ([#24](https://github.com/onlooker-community/ecosystem/issues/24)) ([ff55e39](https://github.com/onlooker-community/ecosystem/commit/ff55e397a0c0adc3e76f66aba12c6b237149ad17))
* **hooks:** emit canonical schema events for tool history :sparkles: ([1e49a24](https://github.com/onlooker-community/ecosystem/commit/1e49a24bfb930942fa477b594395ef352618f574))
* **hooks:** enrich tool.file.read with read chunking observability ([#25](https://github.com/onlooker-community/ecosystem/issues/25)) ([8eb23c8](https://github.com/onlooker-community/ecosystem/commit/8eb23c8f4f03dfbeb701a30de1fa50c1c8ee48ac))
* **hooks:** track skill usage via skill.invoked events ([23fff0f](https://github.com/onlooker-community/ecosystem/commit/23fff0f0bfad8ab91788d8c45a0457d099d2e870))
* **hooks:** track tool call sequence on every PreToolUse :sparkles: ([0ad9546](https://github.com/onlooker-community/ecosystem/commit/0ad95465cc22a237e26115a67814a6e7b2951b1d))
* **inspector:** ship the per-edit lint/typecheck plugin ([#88](https://github.com/onlooker-community/ecosystem/issues/88)) ([2018243](https://github.com/onlooker-community/ecosystem/commit/201824384abd6a4fc5f4395266924aa413a2ffd1))
* **librarian:** /librarian review skill closes promotion loop :tada: ([#68](https://github.com/onlooker-community/ecosystem/issues/68)) ([8f3e3db](https://github.com/onlooker-community/ecosystem/commit/8f3e3dbdf6f08dceb0cf61d46281936a4f9954de))
* **librarian:** implement conflict detection for memory promotion scanning ([#115](https://github.com/onlooker-community/ecosystem/issues/115)) ([8699577](https://github.com/onlooker-community/ecosystem/commit/86995773cb44127d915b5aea53aed66c771d8bfb))
* **librarian:** land plugin end-to-end with memory layer designs :seedling: ([#55](https://github.com/onlooker-community/ecosystem/issues/55)) ([d4821ef](https://github.com/onlooker-community/ecosystem/commit/d4821efabfeb587e460e898d7db8f92fcc3f2c61))
* **lineage:** introduce per-change provenance plugin ([#83](https://github.com/onlooker-community/ecosystem/issues/83)) ([86b00d3](https://github.com/onlooker-community/ecosystem/commit/86b00d3d7393e2b63c5b04d60692fc89f202bf6c))
* **lint:** add marketplace cross-reference linter :nail_care: ([0f48817](https://github.com/onlooker-community/ecosystem/commit/0f488170326659ef1d0b8bd7ae4d207c78a43694))
* **lint:** add plugin manifest validator :nail_care: ([e12615f](https://github.com/onlooker-community/ecosystem/commit/e12615ff99d43caf59d5e215d882c0acb3352c01))
* **plugins:** installation enables plugins — remove per-plugin 'enabled' config key ([#108](https://github.com/onlooker-community/ecosystem/issues/108)) ([45e4e6b](https://github.com/onlooker-community/ecosystem/commit/45e4e6bd29a0a7545dbd5007bf3f09600e1be391))
* **plugins:** persist structured JSON and emit onlooker.artifact.ready :outbox_tray: ([#103](https://github.com/onlooker-community/ecosystem/issues/103)) ([9b689a4](https://github.com/onlooker-community/ecosystem/commit/9b689a41aa4bdb481fef93b484e6446da731e8f1))
* **prompt-rules:** deterministic regex-triggered guidance injection :relieved: ([#28](https://github.com/onlooker-community/ecosystem/issues/28)) ([662c811](https://github.com/onlooker-community/ecosystem/commit/662c8119657cebc350900f859c43dbaca97d6703))
* **scribe:** intent documentation from agent activity :pencil2: ([#50](https://github.com/onlooker-community/ecosystem/issues/50)) ([f0a95d1](https://github.com/onlooker-community/ecosystem/commit/f0a95d1058e36d1bb5f0f645964d9e88e8f98b66))
* **tribunal:** add multi-agent code review plugin :sparkles: ([#30](https://github.com/onlooker-community/ecosystem/issues/30)) ([893f24a](https://github.com/onlooker-community/ecosystem/commit/893f24a8876fdd6ccb5c7dcf2636a7c902e88949))
* **warden:** untrusted-content gate enforcing the Agents Rule of Two :shield: ([#53](https://github.com/onlooker-community/ecosystem/issues/53)) ([210aa51](https://github.com/onlooker-community/ecosystem/commit/210aa51bff66226a0eec1f17292a2af4ea4ef56a))


### Bug Fixes

* **cartographer:** correct typo in release-please bump-patch key :face_with_spiral_eyes: ([#91](https://github.com/onlooker-community/ecosystem/issues/91)) ([dfab160](https://github.com/onlooker-community/ecosystem/commit/dfab1602afda2b6255a72b0975ebab9289d75b8e))
* **ci:** apply release-please extra-files for Claude plugin manifests ([#17](https://github.com/onlooker-community/ecosystem/issues/17)) ([da9913c](https://github.com/onlooker-community/ecosystem/commit/da9913ca4f7497280edc34f8c64baa903c1e6754))
* **ci:** checkout release tag before npm publish :relieved: ([bc7bbdc](https://github.com/onlooker-community/ecosystem/commit/bc7bbdc7a886a55ba8f04fe09bfa60043648c766))
* **ci:** grant id-token write for npm provenance on publish ([c78c9f0](https://github.com/onlooker-community/ecosystem/commit/c78c9f054c1d48ca8a83d0d26b76ce991fffe51b))
* **ci:** parse release-please paths_released JSON for npm publish ([749e1a0](https://github.com/onlooker-community/ecosystem/commit/749e1a02b563f37f81a8da21fc3f6e10e179314a))
* **ci:** stop upgrading npm globally before publish ([a7c7a0e](https://github.com/onlooker-community/ecosystem/commit/a7c7a0e1f25aee1bbb75bdd2af130dbc276480a6))
* **ci:** use HTTPS repository URL for npm provenance ([a7e8927](https://github.com/onlooker-community/ecosystem/commit/a7e89275c5a025a8afee009853265b717091f6ca))
* **ci:** use paths_released to gate npm publish :rage: ([#37](https://github.com/onlooker-community/ecosystem/issues/37)) ([c62b17f](https://github.com/onlooker-community/ecosystem/commit/c62b17f7e1352cfe260a23c8f48be30f72edbbed))
* **compass:** resolve MultiEdit file path from the top-level field ([#85](https://github.com/onlooker-community/ecosystem/issues/85)) ([468abaa](https://github.com/onlooker-community/ecosystem/commit/468abaaad4bef59fe4308bd8887dfcf6d633921a))
* **counsel:** drop unsupported --max-tokens flag from claude synthesis call :relieved: ([#79](https://github.com/onlooker-community/ecosystem/issues/79)) ([ade85ce](https://github.com/onlooker-community/ecosystem/commit/ade85cecb3243781f47e14fea4990ce31e69e8f4))
* **counsel:** stop pipefail from discarding all events on large logs :relieved: ([#78](https://github.com/onlooker-community/ecosystem/issues/78)) ([638347d](https://github.com/onlooker-community/ecosystem/commit/638347dec3b9df740b7a85c3e475fa2ffe5d054b))
* **emitter:** make emission dependency-free and fail-open :relieved: ([#99](https://github.com/onlooker-community/ecosystem/issues/99)) ([0dda7f8](https://github.com/onlooker-community/ecosystem/commit/0dda7f803ed2dfa28561bd8d9e4193b2b18e5bbf))
* **historian:** export CLAUDE_PLUGIN_ROOT so config loads correctly :bug: ([#112](https://github.com/onlooker-community/ecosystem/issues/112)) ([f24b0b4](https://github.com/onlooker-community/ecosystem/commit/f24b0b4375c64385fefd329cd07d8874785002e9))
* **historian:** repair CI broken by embedder check + document PR workflow :nail_care: ([#106](https://github.com/onlooker-community/ecosystem/issues/106)) ([02062a2](https://github.com/onlooker-community/ecosystem/commit/02062a21163e084705dae9cf421719b6e5a7b306))
* **hooks:** replace flock with portable mkdir mutex :bug: ([3dffa6f](https://github.com/onlooker-community/ecosystem/commit/3dffa6f5e43ef9f3c117f2406ddd03ce485df1cd))
* **package:** update repository URL format in package.json ([591ce9f](https://github.com/onlooker-community/ecosystem/commit/591ce9f54dd605ec04ceb77b9dcca40b3e08621e))
* **plugins:** glob-discover ecosystem root so sub-plugins work from cache :relieved: ([#110](https://github.com/onlooker-community/ecosystem/issues/110)) ([3639240](https://github.com/onlooker-community/ecosystem/commit/3639240383e1b820e5d8ea42639e0b863ef0d90e))
* **release:** sync marketplace.json out-of-band :relieved: ([0d2a0a3](https://github.com/onlooker-community/ecosystem/commit/0d2a0a38c0c4ee0e400b9a143a4be7904ea3f70a))
* **scribe:** mark hook scripts executable :relieved: ([#64](https://github.com/onlooker-community/ecosystem/issues/64)) ([05603e5](https://github.com/onlooker-community/ecosystem/commit/05603e56895c009c1435d1712592adbbc4c15e61))
* **tribunal:** persist all artifacts on every iteration including retries :relieved: ([#41](https://github.com/onlooker-community/ecosystem/issues/41)) ([1636105](https://github.com/onlooker-community/ecosystem/commit/163610535a4ce0fa73c8fb82dc5c6296d2d1065a))
* vendor portable-lock.sh into cartographer and governor ([#73](https://github.com/onlooker-community/ecosystem/issues/73)) ([ab2c354](https://github.com/onlooker-community/ecosystem/commit/ab2c354b131c26cc642ebb51e84a043dc43cbaa1))


### Performance Improvements

* **bursar:** collapse process forks in SessionEnd hot path :relieved: ([#101](https://github.com/onlooker-community/ecosystem/issues/101)) ([7a426fe](https://github.com/onlooker-community/ecosystem/commit/7a426fe359785eca35ea1ad61523b05fda79e0da))
* **historian:** fix O(n²) chunk loop and embedder false-positive :relieved: ([4ef130a](https://github.com/onlooker-community/ecosystem/commit/4ef130a4c01ec378da5b4d8baeeb7b4fb6059272))

## [0.31.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.31.1...ecosystem-v0.31.2) (2026-08-01)


### Bug Fixes

* **historian:** export CLAUDE_PLUGIN_ROOT so config loads correctly :bug: ([#112](https://github.com/onlooker-community/ecosystem/issues/112)) ([f24b0b4](https://github.com/onlooker-community/ecosystem/commit/f24b0b4375c64385fefd329cd07d8874785002e9))

## [0.31.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.31.0...ecosystem-v0.31.1) (2026-08-01)


### Bug Fixes

* **plugins:** glob-discover ecosystem root so sub-plugins work from cache :relieved: ([#110](https://github.com/onlooker-community/ecosystem/issues/110)) ([3639240](https://github.com/onlooker-community/ecosystem/commit/3639240383e1b820e5d8ea42639e0b863ef0d90e))

## [0.31.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.30.1...ecosystem-v0.31.0) (2026-07-03)


### Features

* **plugins:** installation enables plugins — remove per-plugin 'enabled' config key ([#108](https://github.com/onlooker-community/ecosystem/issues/108)) ([45e4e6b](https://github.com/onlooker-community/ecosystem/commit/45e4e6bd29a0a7545dbd5007bf3f09600e1be391))

## [0.30.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.30.0...ecosystem-v0.30.1) (2026-06-28)


### Bug Fixes

* **historian:** repair CI broken by embedder check + document PR workflow :nail_care: ([#106](https://github.com/onlooker-community/ecosystem/issues/106)) ([02062a2](https://github.com/onlooker-community/ecosystem/commit/02062a21163e084705dae9cf421719b6e5a7b306))


### Performance Improvements

* **historian:** fix O(n²) chunk loop and embedder false-positive :relieved: ([4ef130a](https://github.com/onlooker-community/ecosystem/commit/4ef130a4c01ec378da5b4d8baeeb7b4fb6059272))

## [0.30.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.29.3...ecosystem-v0.30.0) (2026-06-24)


### Features

* **plugins:** persist structured JSON and emit onlooker.artifact.ready :outbox_tray: ([#103](https://github.com/onlooker-community/ecosystem/issues/103)) ([9b689a4](https://github.com/onlooker-community/ecosystem/commit/9b689a41aa4bdb481fef93b484e6446da731e8f1))

## [0.29.3](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.29.2...ecosystem-v0.29.3) (2026-06-24)


### Performance Improvements

* **bursar:** collapse process forks in SessionEnd hot path :relieved: ([#101](https://github.com/onlooker-community/ecosystem/issues/101)) ([7a426fe](https://github.com/onlooker-community/ecosystem/commit/7a426fe359785eca35ea1ad61523b05fda79e0da))

## [0.29.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.29.1...ecosystem-v0.29.2) (2026-06-21)


### Bug Fixes

* **emitter:** make emission dependency-free and fail-open :relieved: ([#99](https://github.com/onlooker-community/ecosystem/issues/99)) ([0dda7f8](https://github.com/onlooker-community/ecosystem/commit/0dda7f803ed2dfa28561bd8d9e4193b2b18e5bbf))

## [0.29.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.29.0...ecosystem-v0.29.1) (2026-06-15)


### Bug Fixes

* **cartographer:** correct typo in release-please bump-patch key :face_with_spiral_eyes: ([#91](https://github.com/onlooker-community/ecosystem/issues/91)) ([dfab160](https://github.com/onlooker-community/ecosystem/commit/dfab1602afda2b6255a72b0975ebab9289d75b8e))

## [0.29.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.28.1...ecosystem-v0.29.0) (2026-06-15)


### Features

* **inspector:** ship the per-edit lint/typecheck plugin ([#88](https://github.com/onlooker-community/ecosystem/issues/88)) ([2018243](https://github.com/onlooker-community/ecosystem/commit/201824384abd6a4fc5f4395266924aa413a2ffd1))

## [0.28.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.28.0...ecosystem-v0.28.1) (2026-06-12)


### Bug Fixes

* **compass:** resolve MultiEdit file path from the top-level field ([#85](https://github.com/onlooker-community/ecosystem/issues/85)) ([468abaa](https://github.com/onlooker-community/ecosystem/commit/468abaaad4bef59fe4308bd8887dfcf6d633921a))

## [0.28.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.27.0...ecosystem-v0.28.0) (2026-06-12)


### Features

* **lineage:** introduce per-change provenance plugin ([#83](https://github.com/onlooker-community/ecosystem/issues/83)) ([86b00d3](https://github.com/onlooker-community/ecosystem/commit/86b00d3d7393e2b63c5b04d60692fc89f202bf6c))

## [0.27.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.26.1...ecosystem-v0.27.0) (2026-06-12)


### Features

* **bursar:** introduce multi-session budget rollup plugin ([#81](https://github.com/onlooker-community/ecosystem/issues/81)) ([b11e687](https://github.com/onlooker-community/ecosystem/commit/b11e687744bab70a94025c46c4aaa58fb7ea97f4))

## [0.26.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.26.0...ecosystem-v0.26.1) (2026-06-12)


### Bug Fixes

* **counsel:** drop unsupported --max-tokens flag from claude synthesis call :relieved: ([#79](https://github.com/onlooker-community/ecosystem/issues/79)) ([ade85ce](https://github.com/onlooker-community/ecosystem/commit/ade85cecb3243781f47e14fea4990ce31e69e8f4))
* **counsel:** stop pipefail from discarding all events on large logs :relieved: ([#78](https://github.com/onlooker-community/ecosystem/issues/78)) ([638347d](https://github.com/onlooker-community/ecosystem/commit/638347dec3b9df740b7a85c3e475fa2ffe5d054b))

## [0.26.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.25.1...ecosystem-v0.26.0) (2026-06-11)


### Features

* **counsel:** add /counsel on-demand weekly-review command :rocket: ([#76](https://github.com/onlooker-community/ecosystem/issues/76)) ([8ce951c](https://github.com/onlooker-community/ecosystem/commit/8ce951cd5cb7b173f194f86c2960a31fb0d6889d))

## [0.25.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.25.0...ecosystem-v0.25.1) (2026-06-10)


### Bug Fixes

* vendor portable-lock.sh into cartographer and governor ([#73](https://github.com/onlooker-community/ecosystem/issues/73)) ([ab2c354](https://github.com/onlooker-community/ecosystem/commit/ab2c354b131c26cc642ebb51e84a043dc43cbaa1))

## [0.25.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.24.0...ecosystem-v0.25.0) (2026-06-04)


### Features

* **assayer:** introduce claim-verification plugin ([#70](https://github.com/onlooker-community/ecosystem/issues/70)) ([1d0500b](https://github.com/onlooker-community/ecosystem/commit/1d0500b64f8cd670d1cfa1ac070182d72696bdfd))

## [0.24.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.23.1...ecosystem-v0.24.0) (2026-06-04)


### Features

* **librarian:** /librarian review skill closes promotion loop :tada: ([#68](https://github.com/onlooker-community/ecosystem/issues/68)) ([8f3e3db](https://github.com/onlooker-community/ecosystem/commit/8f3e3dbdf6f08dceb0cf61d46281936a4f9954de))

## [0.23.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.23.0...ecosystem-v0.23.1) (2026-06-04)


### Bug Fixes

* **scribe:** mark hook scripts executable :relieved: ([#64](https://github.com/onlooker-community/ecosystem/issues/64)) ([05603e5](https://github.com/onlooker-community/ecosystem/commit/05603e56895c009c1435d1712592adbbc4c15e61))

## [0.23.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.22.0...ecosystem-v0.23.0) (2026-06-04)


### Features

* **ecosystem:** emit memory.recalled at SessionStart :link: ([#62](https://github.com/onlooker-community/ecosystem/issues/62)) ([d5876f9](https://github.com/onlooker-community/ecosystem/commit/d5876f9f819165cc07d691d733662b549863b7f5))
* **historian:** retrieval pipeline + ollama embedder :telescope: ([#61](https://github.com/onlooker-community/ecosystem/issues/61)) ([7eae752](https://github.com/onlooker-community/ecosystem/commit/7eae752a288c4678ab093042469f2e65d428f0d9))

## [0.22.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.21.0...ecosystem-v0.22.0) (2026-06-04)


### Features

* **historian:** introduce SessionEnd indexing :spiral_notepad: ([#59](https://github.com/onlooker-community/ecosystem/issues/59)) ([dd6c7f6](https://github.com/onlooker-community/ecosystem/commit/dd6c7f6ea872437cab6b16de50838dfc72750c7b))

## [0.21.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.20.0...ecosystem-v0.21.0) (2026-06-04)


### Features

* **curator:** introduce plugin with cheap-tier checks :microscope: ([#57](https://github.com/onlooker-community/ecosystem/issues/57)) ([7f9fa18](https://github.com/onlooker-community/ecosystem/commit/7f9fa18bbde29c8b5bd1eaad185bd4c5595a3762))

## [0.20.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.19.0...ecosystem-v0.20.0) (2026-06-04)


### Features

* **librarian:** land plugin end-to-end with memory layer designs :seedling: ([#55](https://github.com/onlooker-community/ecosystem/issues/55)) ([d4821ef](https://github.com/onlooker-community/ecosystem/commit/d4821efabfeb587e460e898d7db8f92fcc3f2c61))

## [0.19.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.18.0...ecosystem-v0.19.0) (2026-06-02)


### Features

* **warden:** untrusted-content gate enforcing the Agents Rule of Two :shield: ([#53](https://github.com/onlooker-community/ecosystem/issues/53)) ([210aa51](https://github.com/onlooker-community/ecosystem/commit/210aa51bff66226a0eec1f17292a2af4ea4ef56a))

## [0.18.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.17.0...ecosystem-v0.18.0) (2026-06-02)


### Features

* **counsel:** weekly observability synthesis and coaching brief :robot: ([#51](https://github.com/onlooker-community/ecosystem/issues/51)) ([6364586](https://github.com/onlooker-community/ecosystem/commit/63645863cf3a1d7bbf0353aacb9b71e4f977dd56))

## [0.17.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.16.0...ecosystem-v0.17.0) (2026-06-01)


### Features

* **compass:** pre-write intent clarity gate plugin :compass: ([#47](https://github.com/onlooker-community/ecosystem/issues/47)) ([144c2ef](https://github.com/onlooker-community/ecosystem/commit/144c2ef44d28bab3dcec14a9eace7ec76470d090))
* **scribe:** intent documentation from agent activity :pencil2: ([#50](https://github.com/onlooker-community/ecosystem/issues/50)) ([f0a95d1](https://github.com/onlooker-community/ecosystem/commit/f0a95d1058e36d1bb5f0f645964d9e88e8f98b66))

## [0.16.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.15.2...ecosystem-v0.16.0) (2026-05-26)


### Features

* **governor:** resource governance and budget enforcement plugin :rocket: ([#43](https://github.com/onlooker-community/ecosystem/issues/43)) ([04e6d70](https://github.com/onlooker-community/ecosystem/commit/04e6d7051f27db752bb121d389d65b4d8ade04ad))

## [0.15.2](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.15.1...ecosystem-v0.15.2) (2026-05-25)


### Bug Fixes

* **tribunal:** persist all artifacts on every iteration including retries :relieved: ([#41](https://github.com/onlooker-community/ecosystem/issues/41)) ([1636105](https://github.com/onlooker-community/ecosystem/commit/163610535a4ce0fa73c8fb82dc5c6296d2d1065a))

## [0.15.1](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.15.0...ecosystem-v0.15.1) (2026-05-25)


### Bug Fixes

* **ci:** use paths_released to gate npm publish :rage: ([#37](https://github.com/onlooker-community/ecosystem/issues/37)) ([c62b17f](https://github.com/onlooker-community/ecosystem/commit/c62b17f7e1352cfe260a23c8f48be30f72edbbed))

## [0.15.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.14.0...ecosystem-v0.15.0) (2026-05-25)


### Features

* **cartographer:** add proactive instruction-file audit plugin :mag: ([#35](https://github.com/onlooker-community/ecosystem/issues/35)) ([387d00a](https://github.com/onlooker-community/ecosystem/commit/387d00ad04da5aae91048254ad0526bb674ed498))

## [0.14.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.13.0...ecosystem-v0.14.0) (2026-05-25)


### Features

* **echo:** add prompt regression detection plugin ([#32](https://github.com/onlooker-community/ecosystem/issues/32)) ([65274d4](https://github.com/onlooker-community/ecosystem/commit/65274d4d8326950d6c998ca292fed13b1b8c493b))

## [0.13.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.12.0...ecosystem-v0.13.0) (2026-05-24)


### Features

* **tribunal:** add multi-agent code review plugin :sparkles: ([#30](https://github.com/onlooker-community/ecosystem/issues/30)) ([893f24a](https://github.com/onlooker-community/ecosystem/commit/893f24a8876fdd6ccb5c7dcf2636a7c902e88949))

## [0.12.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.11.0...ecosystem-v0.12.0) (2026-05-23)


### Features

* **prompt-rules:** deterministic regex-triggered guidance injection :relieved: ([#28](https://github.com/onlooker-community/ecosystem/issues/28)) ([662c811](https://github.com/onlooker-community/ecosystem/commit/662c8119657cebc350900f859c43dbaca97d6703))

## [0.11.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.10.0...ecosystem-v0.11.0) (2026-05-23)


### Features

* **archivist:** introduce structured session memory plugin :rocket: ([378fff3](https://github.com/onlooker-community/ecosystem/commit/378fff3c14b40644af45b1a2335992e7b0428160))
* **coverage:** report node + bash coverage on every PR :sparkles: ([cb5d122](https://github.com/onlooker-community/ecosystem/commit/cb5d1221ad20e6257d66b507897dae14549a870f))
* **lint:** add marketplace cross-reference linter :nail_care: ([0f48817](https://github.com/onlooker-community/ecosystem/commit/0f488170326659ef1d0b8bd7ae4d207c78a43694))
* **lint:** add plugin manifest validator :nail_care: ([e12615f](https://github.com/onlooker-community/ecosystem/commit/e12615ff99d43caf59d5e215d882c0acb3352c01))


### Bug Fixes

* **hooks:** replace flock with portable mkdir mutex :bug: ([3dffa6f](https://github.com/onlooker-community/ecosystem/commit/3dffa6f5e43ef9f3c117f2406ddd03ce485df1cd))
* **release:** sync marketplace.json out-of-band :relieved: ([0d2a0a3](https://github.com/onlooker-community/ecosystem/commit/0d2a0a38c0c4ee0e400b9a143a4be7904ea3f70a))

## [0.10.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.9.0...ecosystem-v0.10.0) (2026-05-22)


### Features

* **hooks:** enrich tool.file.read with read chunking observability ([#25](https://github.com/onlooker-community/ecosystem/issues/25)) ([8eb23c8](https://github.com/onlooker-community/ecosystem/commit/8eb23c8f4f03dfbeb701a30de1fa50c1c8ee48ac))

## [0.9.0](https://github.com/onlooker-community/ecosystem/compare/ecosystem-v0.8.0...ecosystem-v0.9.0) (2026-05-22)


### Features

* add configuration and hooks for agent spawn tracking ([3ef4590](https://github.com/onlooker-community/ecosystem/commit/3ef459006bbbda246604bdd1ffaf9af0a59f9740))
* add settings.json for plugin configuration ([67fbdfe](https://github.com/onlooker-community/ecosystem/commit/67fbdfe37f067a45801e7d0355c4a533b687f6b2))
* **hooks:** add PreCompact and PostCompact context compaction trackers ([#15](https://github.com/onlooker-community/ecosystem/issues/15)) ([1ec5632](https://github.com/onlooker-community/ecosystem/commit/1ec5632404676ed8b35d324b79ad71a2e9093505))
* **hooks:** add SessionStart and SessionEnd session trackers ([#10](https://github.com/onlooker-community/ecosystem/issues/10)) ([a48d680](https://github.com/onlooker-community/ecosystem/commit/a48d680dd24c98e79ef1c0401b07483ecebf9e8b))
* **hooks:** add TaskCreated and TaskCompleted task lifecycle trackers ([#21](https://github.com/onlooker-community/ecosystem/issues/21)) ([986ffa8](https://github.com/onlooker-community/ecosystem/commit/986ffa84bdd857a464ca0d556671628190ed27bc))
* **hooks:** add UserPromptSubmit turn and session duration trackers ([#12](https://github.com/onlooker-community/ecosystem/issues/12)) ([cbb7657](https://github.com/onlooker-community/ecosystem/commit/cbb7657979ed144efce506e6b487e037679b9462))
* **hooks:** add WorktreeCreate and WorktreeRemove lifecycle trackers ([#24](https://github.com/onlooker-community/ecosystem/issues/24)) ([ff55e39](https://github.com/onlooker-community/ecosystem/commit/ff55e397a0c0adc3e76f66aba12c6b237149ad17))
* **hooks:** emit canonical schema events for tool history :sparkles: ([1e49a24](https://github.com/onlooker-community/ecosystem/commit/1e49a24bfb930942fa477b594395ef352618f574))
* **hooks:** track skill usage via skill.invoked events ([23fff0f](https://github.com/onlooker-community/ecosystem/commit/23fff0f0bfad8ab91788d8c45a0457d099d2e870))
* **hooks:** track tool call sequence on every PreToolUse :sparkles: ([0ad9546](https://github.com/onlooker-community/ecosystem/commit/0ad95465cc22a237e26115a67814a6e7b2951b1d))


### Bug Fixes

* **ci:** apply release-please extra-files for Claude plugin manifests ([#17](https://github.com/onlooker-community/ecosystem/issues/17)) ([da9913c](https://github.com/onlooker-community/ecosystem/commit/da9913ca4f7497280edc34f8c64baa903c1e6754))
* **ci:** checkout release tag before npm publish :relieved: ([bc7bbdc](https://github.com/onlooker-community/ecosystem/commit/bc7bbdc7a886a55ba8f04fe09bfa60043648c766))
* **ci:** grant id-token write for npm provenance on publish ([c78c9f0](https://github.com/onlooker-community/ecosystem/commit/c78c9f054c1d48ca8a83d0d26b76ce991fffe51b))
* **ci:** parse release-please paths_released JSON for npm publish ([749e1a0](https://github.com/onlooker-community/ecosystem/commit/749e1a02b563f37f81a8da21fc3f6e10e179314a))
* **ci:** stop upgrading npm globally before publish ([a7c7a0e](https://github.com/onlooker-community/ecosystem/commit/a7c7a0e1f25aee1bbb75bdd2af130dbc276480a6))
* **ci:** use HTTPS repository URL for npm provenance ([a7e8927](https://github.com/onlooker-community/ecosystem/commit/a7e89275c5a025a8afee009853265b717091f6ca))
* **package:** update repository URL format in package.json ([591ce9f](https://github.com/onlooker-community/ecosystem/commit/591ce9f54dd605ec04ceb77b9dcca40b3e08621e))

## [0.8.0](https://github.com/onlooker-community/ecosystem/compare/v0.7.2...v0.8.0) (2026-05-22)


### Features

* **hooks:** add TaskCreated and TaskCompleted task lifecycle trackers ([#21](https://github.com/onlooker-community/ecosystem/issues/21)) ([986ffa8](https://github.com/onlooker-community/ecosystem/commit/986ffa84bdd857a464ca0d556671628190ed27bc))

## [0.7.2](https://github.com/onlooker-community/ecosystem/compare/v0.7.1...v0.7.2) (2026-05-22)


### Bug Fixes

* **ci:** grant id-token write for npm provenance on publish ([c78c9f0](https://github.com/onlooker-community/ecosystem/commit/c78c9f054c1d48ca8a83d0d26b76ce991fffe51b))

## [0.7.1](https://github.com/onlooker-community/ecosystem/compare/v0.7.0...v0.7.1) (2026-05-22)


### Bug Fixes

* **ci:** parse release-please paths_released JSON for npm publish ([749e1a0](https://github.com/onlooker-community/ecosystem/commit/749e1a02b563f37f81a8da21fc3f6e10e179314a))

## [0.7.0](https://github.com/onlooker-community/ecosystem/compare/v0.6.0...v0.7.0) (2026-05-22)


### Features

* **hooks:** add PreCompact and PostCompact context compaction trackers ([#15](https://github.com/onlooker-community/ecosystem/issues/15)) ([1ec5632](https://github.com/onlooker-community/ecosystem/commit/1ec5632404676ed8b35d324b79ad71a2e9093505))


### Bug Fixes

* **ci:** apply release-please extra-files for Claude plugin manifests ([#17](https://github.com/onlooker-community/ecosystem/issues/17)) ([da9913c](https://github.com/onlooker-community/ecosystem/commit/da9913ca4f7497280edc34f8c64baa903c1e6754))


### Chores

* enhance release workflow for npm packages ([3b37b56](https://github.com/onlooker-community/ecosystem/commit/3b37b56270a13fec95c2cd6ee8816ba5725a680a))
* remove npm publish workflow ([5f29c33](https://github.com/onlooker-community/ecosystem/commit/5f29c33baca8c10289d48f8126dc6eb4b4fe8153))
* remove test job from npm publish workflow ([f25bf9d](https://github.com/onlooker-community/ecosystem/commit/f25bf9d65fbe5066fe9963ce8d075fe81dc8e5c9))

## [0.6.0](https://github.com/onlooker-community/ecosystem/compare/v0.5.0...v0.6.0) (2026-05-22)


### Features

* add settings.json for plugin configuration ([67fbdfe](https://github.com/onlooker-community/ecosystem/commit/67fbdfe37f067a45801e7d0355c4a533b687f6b2))

## [0.5.0](https://github.com/onlooker-community/ecosystem/compare/v0.4.0...v0.5.0) (2026-05-22)


### Features

* **hooks:** add UserPromptSubmit turn and session duration trackers ([#12](https://github.com/onlooker-community/ecosystem/issues/12)) ([cbb7657](https://github.com/onlooker-community/ecosystem/commit/cbb7657979ed144efce506e6b487e037679b9462))

## [0.4.0](https://github.com/onlooker-community/ecosystem/compare/v0.3.3...v0.4.0) (2026-05-22)


### Features

* **hooks:** add SessionStart and SessionEnd session trackers ([#10](https://github.com/onlooker-community/ecosystem/issues/10)) ([a48d680](https://github.com/onlooker-community/ecosystem/commit/a48d680dd24c98e79ef1c0401b07483ecebf9e8b))

## [0.3.3](https://github.com/onlooker-community/ecosystem/compare/v0.3.2...v0.3.3) (2026-05-22)


### Chores

* enhance release workflow with conditional publishing ([d14a868](https://github.com/onlooker-community/ecosystem/commit/d14a86858dcdeb3ed87aa00985c2c79f9ca8a4d3))

## [0.3.2](https://github.com/onlooker-community/ecosystem/compare/v0.3.1...v0.3.2) (2026-05-22)


### Bug Fixes

* **ci:** stop upgrading npm globally before publish ([a7c7a0e](https://github.com/onlooker-community/ecosystem/commit/a7c7a0e1f25aee1bbb75bdd2af130dbc276480a6))

## [0.3.1](https://github.com/onlooker-community/ecosystem/compare/v0.3.0...v0.3.1) (2026-05-22)


### Bug Fixes

* **ci:** use HTTPS repository URL for npm provenance ([a7e8927](https://github.com/onlooker-community/ecosystem/commit/a7e89275c5a025a8afee009853265b717091f6ca))

## [0.3.0](https://github.com/onlooker-community/ecosystem/compare/v0.2.1...v0.3.0) (2026-05-21)


### Features

* **hooks:** track skill usage via skill.invoked events ([23fff0f](https://github.com/onlooker-community/ecosystem/commit/23fff0f0bfad8ab91788d8c45a0457d099d2e870))


### Chores

* update GitHub Actions permissions to include id-token ([ca18e61](https://github.com/onlooker-community/ecosystem/commit/ca18e61571b173d1aa6e69cf9031d2daaae1ff72))
* update npm publish configuration in release workflow ([261fa2d](https://github.com/onlooker-community/ecosystem/commit/261fa2d5c9d656ce74f52193be615b860bc78075))

## [0.2.1](https://github.com/onlooker-community/ecosystem/compare/v0.2.0...v0.2.1) (2026-05-21)


### Bug Fixes

* **ci:** checkout release tag before npm publish :relieved: ([bc7bbdc](https://github.com/onlooker-community/ecosystem/commit/bc7bbdc7a886a55ba8f04fe09bfa60043648c766))

## [0.2.0](https://github.com/onlooker-community/ecosystem/compare/v0.1.0...v0.2.0) (2026-05-21)


### Features

* **hooks:** emit canonical schema events for tool history :sparkles: ([1e49a24](https://github.com/onlooker-community/ecosystem/commit/1e49a24bfb930942fa477b594395ef352618f574))
* **hooks:** track tool call sequence on every PreToolUse :sparkles: ([0ad9546](https://github.com/onlooker-community/ecosystem/commit/0ad95465cc22a237e26115a67814a6e7b2951b1d))


### Chores

* **deps:** use published @onlooker-community/schema from npm :relieved: ([efc92d8](https://github.com/onlooker-community/ecosystem/commit/efc92d8171592aa5a5f1c27853387e810fee612f))

## [0.1.0](https://github.com/onlooker-community/ecosystem/compare/v0.0.3...v0.1.0) (2026-05-21)


### Features

* add configuration and hooks for agent spawn tracking ([3ef4590](https://github.com/onlooker-community/ecosystem/commit/3ef459006bbbda246604bdd1ffaf9af0a59f9740))


### Chores

* clean up README.md by removing outdated badge links ([42d47d6](https://github.com/onlooker-community/ecosystem/commit/42d47d602aa7b68db719874a1cf4193433d1bd68))
* remove skills from plugin.json to streamline configuration ([fdfd8eb](https://github.com/onlooker-community/ecosystem/commit/fdfd8eb4faa0c807eff97feb1a20961de1fe154d))

## [0.0.3](https://github.com/onlooker-community/ecosystem/compare/v0.0.2...v0.0.3) (2026-05-21)


### Chores

* update release-please configuration to include custom pull request title pattern ([e860f1c](https://github.com/onlooker-community/ecosystem/commit/e860f1c5a7b58909a53ec38a3b3da89f22f0434c))

## [0.0.2](https://github.com/onlooker-community/ecosystem/compare/v0.0.1...v0.0.2) (2026-05-21)


### Chores

* add .gitignore, update markdownlint configuration, and enhance biome.json settings ([edb47ed](https://github.com/onlooker-community/ecosystem/commit/edb47ed84d847f704668e99ac43e5613e25ab19f))
* add initial project files including configuration, scripts, and license ([dc2a803](https://github.com/onlooker-community/ecosystem/commit/dc2a8034fd5243c2d1a427ad13c0dcef2e92f713))
* initial commit ([71f1f79](https://github.com/onlooker-community/ecosystem/commit/71f1f7993cac154138ea0f8f0db6560a2624bfff))
