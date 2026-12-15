# Changelog

## [0.13.10](https://github.com/onlooker-community/ecosystem/compare/historian-v0.13.9...historian-v0.13.10) (2026-12-15)


### Bug Fixes

* stop shipping config keys that no code acts on :broom: ([#690](https://github.com/onlooker-community/ecosystem/issues/690)) ([07bc978](https://github.com/onlooker-community/ecosystem/commit/07bc978813a799625de81f9ad469a3da3164525e))

## [0.13.9](https://github.com/onlooker-community/ecosystem/compare/historian-v0.13.8...historian-v0.13.9) (2026-12-13)


### Bug Fixes

* **ecosystem:** redact secrets before they reach the event log :lock: ([#678](https://github.com/onlooker-community/ecosystem/issues/678)) ([6d6aa0d](https://github.com/onlooker-community/ecosystem/commit/6d6aa0d2e875c95f8dc5089479417b8db77eac64))

## [0.13.8](https://github.com/onlooker-community/ecosystem/compare/historian-v0.13.7...historian-v0.13.8) (2026-11-22)


### Bug Fixes

* write each event in one append so hooks can't tear it :scissors: ([#622](https://github.com/onlooker-community/ecosystem/issues/622)) ([f5e0d30](https://github.com/onlooker-community/ecosystem/commit/f5e0d30779cb3d6951234dd7a6a29f80c4c0e28d))

## [0.13.7](https://github.com/onlooker-community/ecosystem/compare/historian-v0.13.6...historian-v0.13.7) (2026-11-21)


### Performance Improvements

* ask git only what SessionStart hooks don't already know :scissors: ([#617](https://github.com/onlooker-community/ecosystem/issues/617)) ([98b0fbf](https://github.com/onlooker-community/ecosystem/commit/98b0fbf79c44d46c31cb63251d037bc4cc64ccbe))

## [0.13.6](https://github.com/onlooker-community/ecosystem/compare/historian-v0.13.5...historian-v0.13.6) (2026-11-19)


### Bug Fixes

* **lock:** never vacate a live lock while breaking a stale one :lock: ([#614](https://github.com/onlooker-community/ecosystem/issues/614)) ([672fd89](https://github.com/onlooker-community/ecosystem/commit/672fd89b7298bb5f15fb9701676d973502410d7c))

## [0.13.5](https://github.com/onlooker-community/ecosystem/compare/historian-v0.13.4...historian-v0.13.5) (2026-11-13)


### Performance Improvements

* parse each SessionStart payload once, and hash without cut :scissors: ([#602](https://github.com/onlooker-community/ecosystem/issues/602)) ([8dc2e03](https://github.com/onlooker-community/ecosystem/commit/8dc2e0383308a17fdb8f5752706bdc02ad43252c))

## [0.13.4](https://github.com/onlooker-community/ecosystem/compare/historian-v0.13.3...historian-v0.13.4) (2026-11-10)


### Performance Improvements

* answer config_get from a table the config load builds :card_index: ([#586](https://github.com/onlooker-community/ecosystem/issues/586)) ([34c8b93](https://github.com/onlooker-community/ecosystem/commit/34c8b93ddfc7565a1dfc5a857ea467a099fd3d9c))

## [0.13.3](https://github.com/onlooker-community/ecosystem/compare/historian-v0.13.2...historian-v0.13.3) (2026-11-09)


### Performance Improvements

* start fewer processes in the libs every hook loads :feather: ([#584](https://github.com/onlooker-community/ecosystem/issues/584)) ([dad527e](https://github.com/onlooker-community/ecosystem/commit/dad527ee3dd2b8b8bf95879939c36f9cc2c56fcc))

## [0.13.2](https://github.com/onlooker-community/ecosystem/compare/historian-v0.13.1...historian-v0.13.2) (2026-11-08)


### Bug Fixes

* **cartographer:** find global instruction files in CLAUDE_CONFIG_DIR :compass: ([#580](https://github.com/onlooker-community/ecosystem/issues/580)) ([c1b2759](https://github.com/onlooker-community/ecosystem/commit/c1b275902c025e49afb7d18de88578280a10dcf8))

## [0.13.1](https://github.com/onlooker-community/ecosystem/compare/historian-v0.13.0...historian-v0.13.1) (2026-11-08)


### Performance Improvements

* **emit:** find the emitter in one sort, not one per version :zap: ([#568](https://github.com/onlooker-community/ecosystem/issues/568)) ([2bc0d0e](https://github.com/onlooker-community/ecosystem/commit/2bc0d0eccef4ef3e5e56f1a9dc8f5fd844ab384c))

## [0.13.0](https://github.com/onlooker-community/ecosystem/compare/historian-v0.12.0...historian-v0.13.0) (2026-11-07)


### Features

* **hook-health:** record which kind of SessionStart a run was :mag: ([#566](https://github.com/onlooker-community/ecosystem/issues/566)) ([b2413cb](https://github.com/onlooker-community/ecosystem/commit/b2413cb670502823d8688ad27b0dbeb2cebef7f3))

## [0.12.0](https://github.com/onlooker-community/ecosystem/compare/historian-v0.11.4...historian-v0.12.0) (2026-11-07)


### Features

* **storage:** sweep the store on a schedule :broom: ([#562](https://github.com/onlooker-community/ecosystem/issues/562)) ([d30f522](https://github.com/onlooker-community/ecosystem/commit/d30f522e145f36a5ebe042502609060f62da6b2e))

## [0.11.4](https://github.com/onlooker-community/ecosystem/compare/historian-v0.11.3...historian-v0.11.4) (2026-11-01)


### Bug Fixes

* **skills:** give skill runs their real session ID :label: ([#529](https://github.com/onlooker-community/ecosystem/issues/529)) ([39a435c](https://github.com/onlooker-community/ecosystem/commit/39a435cc5f6f2d6e6897f0bb049aab4914e3d61f))

## [0.11.3](https://github.com/onlooker-community/ecosystem/compare/historian-v0.11.2...historian-v0.11.3) (2026-11-01)


### Bug Fixes

* **skills:** make skill shell blocks run from the tool shell :shell: ([#527](https://github.com/onlooker-community/ecosystem/issues/527)) ([dbbaee2](https://github.com/onlooker-community/ecosystem/commit/dbbaee23a28e1d6c3853b6b4d44ff00410503388))

## [0.11.2](https://github.com/onlooker-community/ecosystem/compare/historian-v0.11.1...historian-v0.11.2) (2026-10-27)


### Bug Fixes

* **historian:** match by terms when the prompt can't embed :lantern: ([#512](https://github.com/onlooker-community/ecosystem/issues/512)) ([c990037](https://github.com/onlooker-community/ecosystem/commit/c990037eea4a20b48a507adec5f16d76dc8e9748))

## [0.11.1](https://github.com/onlooker-community/ecosystem/compare/historian-v0.11.0...historian-v0.11.1) (2026-10-26)


### Bug Fixes

* **historian:** let retrieval reach chunks that never got a vector :lantern: ([#507](https://github.com/onlooker-community/ecosystem/issues/507)) ([0e42219](https://github.com/onlooker-community/ecosystem/commit/0e4221904f766e15b4c4dcef924695eb8adcc5b3))

## [0.11.0](https://github.com/onlooker-community/ecosystem/compare/historian-v0.10.2...historian-v0.11.0) (2026-10-26)


### Features

* **customs:** ask before a secret leaves for the wrong host :passport_control: ([#506](https://github.com/onlooker-community/ecosystem/issues/506)) ([7cb89b5](https://github.com/onlooker-community/ecosystem/commit/7cb89b5551f13fed50aec93a34556c6d951aa93c))
* **historian:** backfill vectors for chunks stored during an outage :seedling: ([#505](https://github.com/onlooker-community/ecosystem/issues/505)) ([e9b03da](https://github.com/onlooker-community/ecosystem/commit/e9b03da383544d873c2be0f4b56fb9a13f7eb86a))

## [0.10.2](https://github.com/onlooker-community/ecosystem/compare/historian-v0.10.1...historian-v0.10.2) (2026-10-15)


### Bug Fixes

* **secrets:** close historian's two leaked shapes :relieved: ([#447](https://github.com/onlooker-community/ecosystem/issues/447)) ([1ea3ac5](https://github.com/onlooker-community/ecosystem/commit/1ea3ac5d9a99aa185e2446b080b4ffe8eb70fb2d))

## [0.10.1](https://github.com/onlooker-community/ecosystem/compare/historian-v0.10.0...historian-v0.10.1) (2026-10-13)


### Performance Improvements

* **project-key:** try the fast hash tiers first :zap: ([#437](https://github.com/onlooker-community/ecosystem/issues/437)) ([9a5a3ab](https://github.com/onlooker-community/ecosystem/commit/9a5a3ab2eaeb2e00a4d16c50f39eb070ebf62e78))

## [0.10.0](https://github.com/onlooker-community/ecosystem/compare/historian-v0.9.2...historian-v0.10.0) (2026-10-12)


### Features

* **envelope:** attribute every event to a repository :world_map: ([#435](https://github.com/onlooker-community/ecosystem/issues/435)) ([ab3fe4d](https://github.com/onlooker-community/ecosystem/commit/ab3fe4d1fd2c6f11d1284a8515efed732ef2aafb))

## [0.9.2](https://github.com/onlooker-community/ecosystem/compare/historian-v0.9.1...historian-v0.9.2) (2026-10-11)


### Bug Fixes

* **plugins:** one project-key lib, not thirteen :detective: ([#432](https://github.com/onlooker-community/ecosystem/issues/432)) ([598b670](https://github.com/onlooker-community/ecosystem/commit/598b670195bc6e717f3172bd06c240a70b39ee73))

## [0.9.1](https://github.com/onlooker-community/ecosystem/compare/historian-v0.9.0...historian-v0.9.1) (2026-10-08)


### Bug Fixes

* **historian:** read config ints as ints :shield: ([#420](https://github.com/onlooker-community/ecosystem/issues/420)) ([0ac35ea](https://github.com/onlooker-community/ecosystem/commit/0ac35eac5a564c212e5e95a4a68774f46ca0a016))

## [0.9.0](https://github.com/onlooker-community/ecosystem/compare/historian-v0.8.0...historian-v0.9.0) (2026-10-04)


### Features

* **config:** add a validating integer accessor :shield: ([#415](https://github.com/onlooker-community/ecosystem/issues/415)) ([879969e](https://github.com/onlooker-community/ecosystem/commit/879969ecc01cf1e293135d52c77aab4985575221))

## [0.8.0](https://github.com/onlooker-community/ecosystem/compare/historian-v0.7.1...historian-v0.8.0) (2026-10-04)


### Features

* **historian:** bound and report the retrieval query :mag: ([#409](https://github.com/onlooker-community/ecosystem/issues/409)) ([e5034eb](https://github.com/onlooker-community/ecosystem/commit/e5034ebef508d3c04ccaf597d89a2bd4318cf7cd))

## [0.7.1](https://github.com/onlooker-community/ecosystem/compare/historian-v0.7.0...historian-v0.7.1) (2026-09-28)


### Bug Fixes

* **historian:** finish an index, and report what it loses :relieved: ([#398](https://github.com/onlooker-community/ecosystem/issues/398)) ([86fbf12](https://github.com/onlooker-community/ecosystem/commit/86fbf12449241dc72856486faae01dbe6b614595))

## [0.7.0](https://github.com/onlooker-community/ecosystem/compare/historian-v0.6.5...historian-v0.7.0) (2026-09-27)


### Features

* **historian:** name the two causes transcript_unavailable merged :mag: ([#397](https://github.com/onlooker-community/ecosystem/issues/397)) ([dac4ab4](https://github.com/onlooker-community/ecosystem/commit/dac4ab4218fd4fe87e3c270b87d13d281b085a4f))


### Bug Fixes

* **historian:** read the transcript shape Claude Code actually writes :mag: ([#395](https://github.com/onlooker-community/ecosystem/issues/395)) ([636436c](https://github.com/onlooker-community/ecosystem/commit/636436c8d8b9be9d679a8e90e3a1d251fb1d37cb))

## [0.6.5](https://github.com/onlooker-community/ecosystem/compare/historian-v0.6.4...historian-v0.6.5) (2026-09-22)


### Bug Fixes

* **hook-health:** stop a re-source relabeling lib_schema :relieved: ([#369](https://github.com/onlooker-community/ecosystem/issues/369)) ([ff2868f](https://github.com/onlooker-community/ecosystem/commit/ff2868f0f609ec29a1efcf665d873d0e5185ba82))

## [0.6.4](https://github.com/onlooker-community/ecosystem/compare/historian-v0.6.3...historian-v0.6.4) (2026-09-21)


### Bug Fixes

* **hook-health:** stop hooks/.. erasing the plugin name :label: ([#367](https://github.com/onlooker-community/ecosystem/issues/367)) ([90af8c1](https://github.com/onlooker-community/ecosystem/commit/90af8c19df9c3536695eaad585608a87a874947d))

## [0.6.3](https://github.com/onlooker-community/ecosystem/compare/historian-v0.6.2...historian-v0.6.3) (2026-09-19)


### Bug Fixes

* **hook-health:** see the runs that die without a trap :footprints: ([#341](https://github.com/onlooker-community/ecosystem/issues/341)) ([92a1a59](https://github.com/onlooker-community/ecosystem/commit/92a1a59d26e571dd13698125346c9144766c23b6))
* **hook-health:** stop reading a killed hook as a healthy one :mag: ([#343](https://github.com/onlooker-community/ecosystem/issues/343)) ([6dfaaaf](https://github.com/onlooker-community/ecosystem/commit/6dfaaafe82c91e47606631f0675bba42f30b4230))

## [0.6.2](https://github.com/onlooker-community/ecosystem/compare/historian-v0.6.1...historian-v0.6.2) (2026-09-13)


### Bug Fixes

* **config:** resolve settings roots in the loader, not at call sites :compass: ([#327](https://github.com/onlooker-community/ecosystem/issues/327)) ([50c5687](https://github.com/onlooker-community/ecosystem/commit/50c56873299401296a6ba6436adba3d56477f331))

## [0.6.1](https://github.com/onlooker-community/ecosystem/compare/historian-v0.6.0...historian-v0.6.1) (2026-09-10)


### Bug Fixes

* **ecosystem:** let each hook keep its own name in the health log :mag: ([#309](https://github.com/onlooker-community/ecosystem/issues/309)) ([de701bf](https://github.com/onlooker-community/ecosystem/commit/de701bf958134709d0884aef018619c685b227de))

## [0.6.0](https://github.com/onlooker-community/ecosystem/compare/historian-v0.5.0...historian-v0.6.0) (2026-09-08)


### Features

* **ecosystem:** stamp the plugin version each session actually runs :mag: ([#305](https://github.com/onlooker-community/ecosystem/issues/305)) ([d58361d](https://github.com/onlooker-community/ecosystem/commit/d58361dbd22909d683087e1a0dde1d644cff6e42))

## [0.5.0](https://github.com/onlooker-community/ecosystem/compare/historian-v0.4.8...historian-v0.5.0) (2026-09-07)


### Features

* **hook-health:** let a record say which vendored copy wrote it :fingerprint: ([#290](https://github.com/onlooker-community/ecosystem/issues/290)) ([37bdbe5](https://github.com/onlooker-community/ecosystem/commit/37bdbe55ec5a01ece82c34dfc8ee95a6c2eda64b))

## [0.4.8](https://github.com/onlooker-community/ecosystem/compare/historian-v0.4.7...historian-v0.4.8) (2026-09-06)


### Bug Fixes

* **emit:** default the sink instead of falling silent :loud_sound: ([#278](https://github.com/onlooker-community/ecosystem/issues/278)) ([1f4c0f9](https://github.com/onlooker-community/ecosystem/commit/1f4c0f9849a03ea610ebba5718ab986cb122246e))

## [0.4.7](https://github.com/onlooker-community/ecosystem/compare/historian-v0.4.6...historian-v0.4.7) (2026-09-06)


### Bug Fixes

* **events:** emit through the newest ecosystem, not the first one listed :satellite: ([#276](https://github.com/onlooker-community/ecosystem/issues/276)) ([1b3541c](https://github.com/onlooker-community/ecosystem/commit/1b3541c8bbeaf9c00a992ee339e2a726fa9e087c))

## [0.4.6](https://github.com/onlooker-community/ecosystem/compare/historian-v0.4.5...historian-v0.4.6) (2026-09-06)


### Bug Fixes

* **emit:** stop doubling the path that silenced three plugins :relieved: ([#261](https://github.com/onlooker-community/ecosystem/issues/261)) ([ae9c6a8](https://github.com/onlooker-community/ecosystem/commit/ae9c6a8aca309737e03028d1182cf2d4dcf39acb))

## [0.4.5](https://github.com/onlooker-community/ecosystem/compare/historian-v0.4.4...historian-v0.4.5) (2026-09-05)


### Bug Fixes

* **hooks:** attribute nested sessions to their own id :straight_ruler: ([#252](https://github.com/onlooker-community/ecosystem/issues/252)) ([74b34ec](https://github.com/onlooker-community/ecosystem/commit/74b34ecdc038d1e90b7a236077601ea1b6ec9ee8))

## [0.4.4](https://github.com/onlooker-community/ecosystem/compare/historian-v0.4.3...historian-v0.4.4) (2026-09-03)


### Performance Improvements

* **clock:** stop paying python3 to ask what time it is :zap: ([#239](https://github.com/onlooker-community/ecosystem/issues/239)) ([2be081c](https://github.com/onlooker-community/ecosystem/commit/2be081c36ac7dd907ca55ce49bba51764aeb4396))

## [0.4.3](https://github.com/onlooker-community/ecosystem/compare/historian-v0.4.2...historian-v0.4.3) (2026-09-03)


### Bug Fixes

* **config:** honor CLAUDE_CONFIG_DIR for user settings :mag: ([#237](https://github.com/onlooker-community/ecosystem/issues/237)) ([057a40d](https://github.com/onlooker-community/ecosystem/commit/057a40d65d221dadef9d6fda235c87e032375235))

## [0.4.2](https://github.com/onlooker-community/ecosystem/compare/historian-v0.4.1...historian-v0.4.2) (2026-08-30)


### Bug Fixes

* **hook-health:** register before sourcing so spans are comparable :straight_ruler: ([#217](https://github.com/onlooker-community/ecosystem/issues/217)) ([20e620a](https://github.com/onlooker-community/ecosystem/commit/20e620a0aacf018993130e05749e8b4e6199726c))

## [0.4.1](https://github.com/onlooker-community/ecosystem/compare/historian-v0.4.0...historian-v0.4.1) (2026-08-30)


### Bug Fixes

* **hook-health:** make duration_ms mean what it claims :straight_ruler: ([#215](https://github.com/onlooker-community/ecosystem/issues/215)) ([0db5750](https://github.com/onlooker-community/ecosystem/commit/0db57505a8beb1fee915457875ed45018de0ec40))

## [0.4.0](https://github.com/onlooker-community/ecosystem/compare/historian-v0.3.5...historian-v0.4.0) (2026-08-29)


### Features

* **hook-health:** measure latency for every plugin hook :bar_chart: ([#213](https://github.com/onlooker-community/ecosystem/issues/213)) ([afcc9ff](https://github.com/onlooker-community/ecosystem/commit/afcc9ffebb206a78330f03a17f82b20198873c37))

## [0.3.5](https://github.com/onlooker-community/ecosystem/compare/historian-v0.3.4...historian-v0.3.5) (2026-08-29)


### Bug Fixes

* **plugins:** vendor config-loader.sh into every plugin :relieved: ([#209](https://github.com/onlooker-community/ecosystem/issues/209)) ([b23c291](https://github.com/onlooker-community/ecosystem/commit/b23c291a1283324171a6fd414a2ecc7b3e766eb4))

## [0.3.4](https://github.com/onlooker-community/ecosystem/compare/historian-v0.3.3...historian-v0.3.4) (2026-08-22)


### Bug Fixes

* **config:** let every config lib find the loader from its own path :broom: ([#198](https://github.com/onlooker-community/ecosystem/issues/198)) ([249fe41](https://github.com/onlooker-community/ecosystem/commit/249fe41bf191db48239c2028ba77a10b3dcb03af))

## [0.3.3](https://github.com/onlooker-community/ecosystem/compare/historian-v0.3.2...historian-v0.3.3) (2026-08-10)


### Bug Fixes

* make the local bats suite tell the truth :mag: ([#135](https://github.com/onlooker-community/ecosystem/issues/135)) ([f0763e0](https://github.com/onlooker-community/ecosystem/commit/f0763e09f3caf2d39c89f28befd12567af0af845))

## [0.3.2](https://github.com/onlooker-community/ecosystem/compare/historian-v0.3.1...historian-v0.3.2) (2026-08-01)


### Bug Fixes

* **historian:** export CLAUDE_PLUGIN_ROOT so config loads correctly :bug: ([#112](https://github.com/onlooker-community/ecosystem/issues/112)) ([f24b0b4](https://github.com/onlooker-community/ecosystem/commit/f24b0b4375c64385fefd329cd07d8874785002e9))

## [0.3.1](https://github.com/onlooker-community/ecosystem/compare/historian-v0.3.0...historian-v0.3.1) (2026-08-01)


### Bug Fixes

* **plugins:** glob-discover ecosystem root so sub-plugins work from cache :relieved: ([#110](https://github.com/onlooker-community/ecosystem/issues/110)) ([3639240](https://github.com/onlooker-community/ecosystem/commit/3639240383e1b820e5d8ea42639e0b863ef0d90e))

## [0.3.0](https://github.com/onlooker-community/ecosystem/compare/historian-v0.2.1...historian-v0.3.0) (2026-07-03)


### Features

* **plugins:** installation enables plugins — remove per-plugin 'enabled' config key ([#108](https://github.com/onlooker-community/ecosystem/issues/108)) ([45e4e6b](https://github.com/onlooker-community/ecosystem/commit/45e4e6bd29a0a7545dbd5007bf3f09600e1be391))

## [0.2.1](https://github.com/onlooker-community/ecosystem/compare/historian-v0.2.0...historian-v0.2.1) (2026-06-28)


### Performance Improvements

* **historian:** fix O(n²) chunk loop and embedder false-positive :relieved: ([4ef130a](https://github.com/onlooker-community/ecosystem/commit/4ef130a4c01ec378da5b4d8baeeb7b4fb6059272))

## [0.2.0](https://github.com/onlooker-community/ecosystem/compare/historian-v0.1.0...historian-v0.2.0) (2026-06-04)


### Features

* **historian:** retrieval pipeline + ollama embedder :telescope: ([#61](https://github.com/onlooker-community/ecosystem/issues/61)) ([7eae752](https://github.com/onlooker-community/ecosystem/commit/7eae752a288c4678ab093042469f2e65d428f0d9))

## [0.1.0](https://github.com/onlooker-community/ecosystem/compare/historian-v0.0.1...historian-v0.1.0) (2026-06-04)


### Features

* **historian:** introduce SessionEnd indexing :spiral_notepad: ([#59](https://github.com/onlooker-community/ecosystem/issues/59)) ([dd6c7f6](https://github.com/onlooker-community/ecosystem/commit/dd6c7f6ea872437cab6b16de50838dfc72750c7b))

## Changelog
