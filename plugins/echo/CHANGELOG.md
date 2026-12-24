# Changelog

## [0.15.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.14.0...echo-v0.15.0) (2026-12-24)


### Features

* **echo:** record measurement calls in the event log :abacus: ([#722](https://github.com/onlooker-community/ecosystem/issues/722)) ([4aee488](https://github.com/onlooker-community/ecosystem/commit/4aee488ebcce1cfc89849eb22af4607303bd4f5c))

## [0.14.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.13.8...echo-v0.14.0) (2026-12-17)


### Features

* record the tokens of every plugin model call :abacus: ([#703](https://github.com/onlooker-community/ecosystem/issues/703)) ([3c0516b](https://github.com/onlooker-community/ecosystem/commit/3c0516b5470f6438fd8c840f8a3e9d0d6ed61fc4))

## [0.13.8](https://github.com/onlooker-community/ecosystem/compare/echo-v0.13.7...echo-v0.13.8) (2026-12-09)


### Bug Fixes

* **plugins:** run the session's claude, and say why it failed :mag: ([#655](https://github.com/onlooker-community/ecosystem/issues/655)) ([15c0476](https://github.com/onlooker-community/ecosystem/commit/15c0476ff2c365b3979943d5f894e040f79f1a65))

## [0.13.7](https://github.com/onlooker-community/ecosystem/compare/echo-v0.13.6...echo-v0.13.7) (2026-12-06)


### Bug Fixes

* **plugins:** give every nested claude call only its prompt :shushing_face: ([#649](https://github.com/onlooker-community/ecosystem/issues/649)) ([fe66c42](https://github.com/onlooker-community/ecosystem/commit/fe66c4256eebc9f04c406b148610aefc47f4c3e5))

## [0.13.6](https://github.com/onlooker-community/ecosystem/compare/echo-v0.13.5...echo-v0.13.6) (2026-11-22)


### Bug Fixes

* write each event in one append so hooks can't tear it :scissors: ([#622](https://github.com/onlooker-community/ecosystem/issues/622)) ([f5e0d30](https://github.com/onlooker-community/ecosystem/commit/f5e0d30779cb3d6951234dd7a6a29f80c4c0e28d))

## [0.13.5](https://github.com/onlooker-community/ecosystem/compare/echo-v0.13.4...echo-v0.13.5) (2026-11-21)


### Performance Improvements

* ask git only what SessionStart hooks don't already know :scissors: ([#617](https://github.com/onlooker-community/ecosystem/issues/617)) ([98b0fbf](https://github.com/onlooker-community/ecosystem/commit/98b0fbf79c44d46c31cb63251d037bc4cc64ccbe))

## [0.13.4](https://github.com/onlooker-community/ecosystem/compare/echo-v0.13.3...echo-v0.13.4) (2026-11-13)


### Performance Improvements

* parse each SessionStart payload once, and hash without cut :scissors: ([#602](https://github.com/onlooker-community/ecosystem/issues/602)) ([8dc2e03](https://github.com/onlooker-community/ecosystem/commit/8dc2e0383308a17fdb8f5752706bdc02ad43252c))

## [0.13.3](https://github.com/onlooker-community/ecosystem/compare/echo-v0.13.2...echo-v0.13.3) (2026-11-10)


### Performance Improvements

* answer config_get from a table the config load builds :card_index: ([#586](https://github.com/onlooker-community/ecosystem/issues/586)) ([34c8b93](https://github.com/onlooker-community/ecosystem/commit/34c8b93ddfc7565a1dfc5a857ea467a099fd3d9c))

## [0.13.2](https://github.com/onlooker-community/ecosystem/compare/echo-v0.13.1...echo-v0.13.2) (2026-11-09)


### Performance Improvements

* start fewer processes in the libs every hook loads :feather: ([#584](https://github.com/onlooker-community/ecosystem/issues/584)) ([dad527e](https://github.com/onlooker-community/ecosystem/commit/dad527ee3dd2b8b8bf95879939c36f9cc2c56fcc))

## [0.13.1](https://github.com/onlooker-community/ecosystem/compare/echo-v0.13.0...echo-v0.13.1) (2026-11-08)


### Bug Fixes

* **cartographer:** find global instruction files in CLAUDE_CONFIG_DIR :compass: ([#580](https://github.com/onlooker-community/ecosystem/issues/580)) ([c1b2759](https://github.com/onlooker-community/ecosystem/commit/c1b275902c025e49afb7d18de88578280a10dcf8))

## [0.13.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.12.2...echo-v0.13.0) (2026-11-07)


### Features

* **hook-health:** record which kind of SessionStart a run was :mag: ([#566](https://github.com/onlooker-community/ecosystem/issues/566)) ([b2413cb](https://github.com/onlooker-community/ecosystem/commit/b2413cb670502823d8688ad27b0dbeb2cebef7f3))

## [0.12.2](https://github.com/onlooker-community/ecosystem/compare/echo-v0.12.1...echo-v0.12.2) (2026-11-01)


### Bug Fixes

* **skills:** make skill shell blocks run from the tool shell :shell: ([#527](https://github.com/onlooker-community/ecosystem/issues/527)) ([dbbaee2](https://github.com/onlooker-community/ecosystem/commit/dbbaee23a28e1d6c3853b6b4d44ff00410503388))

## [0.12.1](https://github.com/onlooker-community/ecosystem/compare/echo-v0.12.0...echo-v0.12.1) (2026-10-25)


### Bug Fixes

* **plugins:** run every nested claude -p with hooks off :scissors: ([#494](https://github.com/onlooker-community/ecosystem/issues/494)) ([c6f4123](https://github.com/onlooker-community/ecosystem/commit/c6f4123f56ba63ff72bf2d17ac6b91fca4e5e349))

## [0.12.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.11.0...echo-v0.12.0) (2026-10-04)


### Features

* **config:** add a validating integer accessor :shield: ([#415](https://github.com/onlooker-community/ecosystem/issues/415)) ([879969e](https://github.com/onlooker-community/ecosystem/commit/879969ecc01cf1e293135d52c77aab4985575221))

## [0.11.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.10.1...echo-v0.11.0) (2026-10-04)


### Features

* **echo:** retire the measured-ineffective stop gate :coffin: ([#411](https://github.com/onlooker-community/ecosystem/issues/411)) ([94687fd](https://github.com/onlooker-community/ecosystem/commit/94687fd3dca766a927a48a117887e54e87b079ff))

## [0.10.1](https://github.com/onlooker-community/ecosystem/compare/echo-v0.10.0...echo-v0.10.1) (2026-10-04)


### Bug Fixes

* **echo:** reject a bad count flag instead of exiting 0 silently :relieved: ([#407](https://github.com/onlooker-community/ecosystem/issues/407)) ([6447776](https://github.com/onlooker-community/ecosystem/commit/644777615da614cf12664374a2bb5638695dd740))

## [0.10.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.9.0...echo-v0.10.0) (2026-10-04)


### Features

* **echo:** measure pairwise discrimination :thinking: ([#405](https://github.com/onlooker-community/ecosystem/issues/405)) ([5305354](https://github.com/onlooker-community/ecosystem/commit/5305354878586eeeeeed962817b0037920ac75ec))

## [0.9.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.8.5...echo-v0.9.0) (2026-09-25)


### Bug Fixes

* **echo:** flag the drift_threshold jump as a behavior change :straight_ruler: ([#375](https://github.com/onlooker-community/ecosystem/issues/375)) ([39b3bba](https://github.com/onlooker-community/ecosystem/commit/39b3bbacb07f4c13fa9ce0a59bfad7a440926869))
* **echo:** measure the judge's spread and set drift_threshold from it :straight_ruler: ([#373](https://github.com/onlooker-community/ecosystem/issues/373)) ([f627834](https://github.com/onlooker-community/ecosystem/commit/f627834d2b6ba5f5b704ab2b031e12177052b9da))

## [0.8.5](https://github.com/onlooker-community/ecosystem/compare/echo-v0.8.4...echo-v0.8.5) (2026-09-23)


### Bug Fixes

* **echo:** terminate a suite that started and scored nothing :satellite: ([#371](https://github.com/onlooker-community/ecosystem/issues/371)) ([bc2c299](https://github.com/onlooker-community/ecosystem/commit/bc2c299e8bb7d618780caa990c705303cf64cfe5))

## [0.8.4](https://github.com/onlooker-community/ecosystem/compare/echo-v0.8.3...echo-v0.8.4) (2026-09-22)


### Bug Fixes

* **hook-health:** stop a re-source relabeling lib_schema :relieved: ([#369](https://github.com/onlooker-community/ecosystem/issues/369)) ([ff2868f](https://github.com/onlooker-community/ecosystem/commit/ff2868f0f609ec29a1efcf665d873d0e5185ba82))

## [0.8.3](https://github.com/onlooker-community/ecosystem/compare/echo-v0.8.2...echo-v0.8.3) (2026-09-21)


### Bug Fixes

* **hook-health:** stop hooks/.. erasing the plugin name :label: ([#367](https://github.com/onlooker-community/ecosystem/issues/367)) ([90af8c1](https://github.com/onlooker-community/ecosystem/commit/90af8c19df9c3536695eaad585608a87a874947d))

## [0.8.2](https://github.com/onlooker-community/ecosystem/compare/echo-v0.8.1...echo-v0.8.2) (2026-09-19)


### Bug Fixes

* **hook-health:** see the runs that die without a trap :footprints: ([#341](https://github.com/onlooker-community/ecosystem/issues/341)) ([92a1a59](https://github.com/onlooker-community/ecosystem/commit/92a1a59d26e571dd13698125346c9144766c23b6))
* **hook-health:** stop reading a killed hook as a healthy one :mag: ([#343](https://github.com/onlooker-community/ecosystem/issues/343)) ([6dfaaaf](https://github.com/onlooker-community/ecosystem/commit/6dfaaafe82c91e47606631f0675bba42f30b4230))

## [0.8.1](https://github.com/onlooker-community/ecosystem/compare/echo-v0.8.0...echo-v0.8.1) (2026-09-17)


### Bug Fixes

* **watch-unmatched:** land the review fixes that missed the merge :bug: ([#333](https://github.com/onlooker-community/ecosystem/issues/333)) ([94b1925](https://github.com/onlooker-community/ecosystem/commit/94b1925f5c06aacdd8d487b113183be4d484fd06))

## [0.8.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.7.0...echo-v0.8.0) (2026-09-16)


### Features

* **watch-unmatched:** tell an idle plugin from a dead one :mag: ([#331](https://github.com/onlooker-community/ecosystem/issues/331)) ([cfc921b](https://github.com/onlooker-community/ecosystem/commit/cfc921b0dbe0e422310426b7c060615132e568b1))

## [0.7.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.6.2...echo-v0.7.0) (2026-09-15)


### Features

* **plugins:** emit the decisions the schema can now express :satellite: ([#329](https://github.com/onlooker-community/ecosystem/issues/329)) ([675ebde](https://github.com/onlooker-community/ecosystem/commit/675ebde1707150d892a52e3612cd993d80681f56))

## [0.6.2](https://github.com/onlooker-community/ecosystem/compare/echo-v0.6.1...echo-v0.6.2) (2026-09-13)


### Bug Fixes

* **config:** resolve settings roots in the loader, not at call sites :compass: ([#327](https://github.com/onlooker-community/ecosystem/issues/327)) ([50c5687](https://github.com/onlooker-community/ecosystem/commit/50c56873299401296a6ba6436adba3d56477f331))

## [0.6.1](https://github.com/onlooker-community/ecosystem/compare/echo-v0.6.0...echo-v0.6.1) (2026-09-10)


### Bug Fixes

* **ecosystem:** let each hook keep its own name in the health log :mag: ([#309](https://github.com/onlooker-community/ecosystem/issues/309)) ([de701bf](https://github.com/onlooker-community/ecosystem/commit/de701bf958134709d0884aef018619c685b227de))

## [0.6.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.5.2...echo-v0.6.0) (2026-09-08)


### Features

* **ecosystem:** stamp the plugin version each session actually runs :mag: ([#305](https://github.com/onlooker-community/ecosystem/issues/305)) ([d58361d](https://github.com/onlooker-community/ecosystem/commit/d58361dbd22909d683087e1a0dde1d644cff6e42))

## [0.5.2](https://github.com/onlooker-community/ecosystem/compare/echo-v0.5.1...echo-v0.5.2) (2026-09-07)


### Bug Fixes

* **echo:** one edit, one verdict across sessions :busts_in_silhouette: ([#303](https://github.com/onlooker-community/ecosystem/issues/303)) ([7119221](https://github.com/onlooker-community/ecosystem/commit/71192217f61276bebc1c2d9496077c5fae170f0f))

## [0.5.1](https://github.com/onlooker-community/ecosystem/compare/echo-v0.5.0...echo-v0.5.1) (2026-09-07)


### Bug Fixes

* **echo:** score a prompt file once, not on every Stop until it is committed :mute: ([#298](https://github.com/onlooker-community/ecosystem/issues/298)) ([67dc26c](https://github.com/onlooker-community/ecosystem/commit/67dc26ceee741bd751f300c1bd14a524deee7f72))

## [0.5.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.4.7...echo-v0.5.0) (2026-09-07)


### Features

* **hook-health:** let a record say which vendored copy wrote it :fingerprint: ([#290](https://github.com/onlooker-community/ecosystem/issues/290)) ([37bdbe5](https://github.com/onlooker-community/ecosystem/commit/37bdbe55ec5a01ece82c34dfc8ee95a6c2eda64b))

## [0.4.7](https://github.com/onlooker-community/ecosystem/compare/echo-v0.4.6...echo-v0.4.7) (2026-09-06)


### Bug Fixes

* **events:** emit through the newest ecosystem, not the first one listed :satellite: ([#276](https://github.com/onlooker-community/ecosystem/issues/276)) ([1b3541c](https://github.com/onlooker-community/ecosystem/commit/1b3541c8bbeaf9c00a992ee339e2a726fa9e087c))

## [0.4.6](https://github.com/onlooker-community/ecosystem/compare/echo-v0.4.5...echo-v0.4.6) (2026-09-06)


### Bug Fixes

* **echo:** watch the tree the session worked in, and grade the right copy :eyes: ([#268](https://github.com/onlooker-community/ecosystem/issues/268)) ([e6650bb](https://github.com/onlooker-community/ecosystem/commit/e6650bb98301a865477dbc88288f3ecb008dc4f6))

## [0.4.5](https://github.com/onlooker-community/ecosystem/compare/echo-v0.4.4...echo-v0.4.5) (2026-09-05)


### Bug Fixes

* **hooks:** attribute nested sessions to their own id :straight_ruler: ([#252](https://github.com/onlooker-community/ecosystem/issues/252)) ([74b34ec](https://github.com/onlooker-community/ecosystem/commit/74b34ecdc038d1e90b7a236077601ea1b6ec9ee8))

## [0.4.4](https://github.com/onlooker-community/ecosystem/compare/echo-v0.4.3...echo-v0.4.4) (2026-09-03)


### Bug Fixes

* **defaults:** ship path defaults that match repos other than this one :broom: ([#241](https://github.com/onlooker-community/ecosystem/issues/241)) ([aa44b98](https://github.com/onlooker-community/ecosystem/commit/aa44b98b320ab88208481b094f8f8032921fdd71))


### Performance Improvements

* **clock:** stop paying python3 to ask what time it is :zap: ([#239](https://github.com/onlooker-community/ecosystem/issues/239)) ([2be081c](https://github.com/onlooker-community/ecosystem/commit/2be081c36ac7dd907ca55ce49bba51764aeb4396))

## [0.4.3](https://github.com/onlooker-community/ecosystem/compare/echo-v0.4.2...echo-v0.4.3) (2026-09-03)


### Bug Fixes

* **config:** honor CLAUDE_CONFIG_DIR for user settings :mag: ([#237](https://github.com/onlooker-community/ecosystem/issues/237)) ([057a40d](https://github.com/onlooker-community/ecosystem/commit/057a40d65d221dadef9d6fda235c87e032375235))

## [0.4.2](https://github.com/onlooker-community/ecosystem/compare/echo-v0.4.1...echo-v0.4.2) (2026-08-30)


### Bug Fixes

* **hook-health:** register before sourcing so spans are comparable :straight_ruler: ([#217](https://github.com/onlooker-community/ecosystem/issues/217)) ([20e620a](https://github.com/onlooker-community/ecosystem/commit/20e620a0aacf018993130e05749e8b4e6199726c))

## [0.4.1](https://github.com/onlooker-community/ecosystem/compare/echo-v0.4.0...echo-v0.4.1) (2026-08-30)


### Bug Fixes

* **hook-health:** make duration_ms mean what it claims :straight_ruler: ([#215](https://github.com/onlooker-community/ecosystem/issues/215)) ([0db5750](https://github.com/onlooker-community/ecosystem/commit/0db57505a8beb1fee915457875ed45018de0ec40))

## [0.4.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.3.3...echo-v0.4.0) (2026-08-29)


### Features

* **hook-health:** measure latency for every plugin hook :bar_chart: ([#213](https://github.com/onlooker-community/ecosystem/issues/213)) ([afcc9ff](https://github.com/onlooker-community/ecosystem/commit/afcc9ffebb206a78330f03a17f82b20198873c37))

## [0.3.3](https://github.com/onlooker-community/ecosystem/compare/echo-v0.3.2...echo-v0.3.3) (2026-08-29)


### Bug Fixes

* **plugins:** vendor config-loader.sh into every plugin :relieved: ([#209](https://github.com/onlooker-community/ecosystem/issues/209)) ([b23c291](https://github.com/onlooker-community/ecosystem/commit/b23c291a1283324171a6fd414a2ecc7b3e766eb4))

## [0.3.2](https://github.com/onlooker-community/ecosystem/compare/echo-v0.3.1...echo-v0.3.2) (2026-08-22)


### Bug Fixes

* **config:** let every config lib find the loader from its own path :broom: ([#198](https://github.com/onlooker-community/ecosystem/issues/198)) ([249fe41](https://github.com/onlooker-community/ecosystem/commit/249fe41bf191db48239c2028ba77a10b3dcb03af))

## [0.3.1](https://github.com/onlooker-community/ecosystem/compare/echo-v0.3.0...echo-v0.3.1) (2026-08-01)


### Bug Fixes

* **plugins:** glob-discover ecosystem root so sub-plugins work from cache :relieved: ([#110](https://github.com/onlooker-community/ecosystem/issues/110)) ([3639240](https://github.com/onlooker-community/ecosystem/commit/3639240383e1b820e5d8ea42639e0b863ef0d90e))

## [0.3.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.2.0...echo-v0.3.0) (2026-07-03)


### Features

* **plugins:** installation enables plugins — remove per-plugin 'enabled' config key ([#108](https://github.com/onlooker-community/ecosystem/issues/108)) ([45e4e6b](https://github.com/onlooker-community/ecosystem/commit/45e4e6bd29a0a7545dbd5007bf3f09600e1be391))

## [0.2.0](https://github.com/onlooker-community/ecosystem/compare/echo-v0.1.0...echo-v0.2.0) (2026-05-25)


### Features

* **echo:** add prompt regression detection plugin ([#32](https://github.com/onlooker-community/ecosystem/issues/32)) ([65274d4](https://github.com/onlooker-community/ecosystem/commit/65274d4d8326950d6c998ca292fed13b1b8c493b))

## [Unreleased]

### Added

- Initial plugin scaffold: `echo-stop-gate.sh` Stop hook
- Config schema (`config.json`) with `watch_paths`, `exclude_paths`, `drift_threshold`, and `evaluation` model settings
- `echo-config.sh`: config loading with `.claude/settings.json` override support
- `echo-events.sh`: canonical `echo.*` event emission via `onlooker-event.mjs`
- `echo-project-key.sh`: stable project key and test_id derivation
- `echo-ulid.sh`: ULID generator for suite and test identifiers
- Recursion guard (`ECHO_NESTED=1`) preventing subprocess re-entry
- Baseline storage under `~/.onlooker/echo/<project-key>/baselines/`
- Emits `echo.suite.started`, `echo.improvement.detected`, `echo.regression.detected`, `echo.suite.complete` against schema v2.2.0
- `merge_recommended` derived from absence of regressions
- `drift`, `baseline_score`, `score_after`, `drift_threshold` populated on `echo.suite.complete` when a prior baseline exists
