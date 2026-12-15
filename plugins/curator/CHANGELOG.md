# Changelog

## [0.8.8](https://github.com/onlooker-community/ecosystem/compare/curator-v0.8.7...curator-v0.8.8) (2026-12-15)


### Bug Fixes

* stop shipping config keys that no code acts on :broom: ([#690](https://github.com/onlooker-community/ecosystem/issues/690)) ([07bc978](https://github.com/onlooker-community/ecosystem/commit/07bc978813a799625de81f9ad469a3da3164525e))

## [0.8.7](https://github.com/onlooker-community/ecosystem/compare/curator-v0.8.6...curator-v0.8.7) (2026-11-22)


### Bug Fixes

* write each event in one append so hooks can't tear it :scissors: ([#622](https://github.com/onlooker-community/ecosystem/issues/622)) ([f5e0d30](https://github.com/onlooker-community/ecosystem/commit/f5e0d30779cb3d6951234dd7a6a29f80c4c0e28d))

## [0.8.6](https://github.com/onlooker-community/ecosystem/compare/curator-v0.8.5...curator-v0.8.6) (2026-11-21)


### Performance Improvements

* ask git only what SessionStart hooks don't already know :scissors: ([#617](https://github.com/onlooker-community/ecosystem/issues/617)) ([98b0fbf](https://github.com/onlooker-community/ecosystem/commit/98b0fbf79c44d46c31cb63251d037bc4cc64ccbe))

## [0.8.5](https://github.com/onlooker-community/ecosystem/compare/curator-v0.8.4...curator-v0.8.5) (2026-11-13)


### Performance Improvements

* parse each SessionStart payload once, and hash without cut :scissors: ([#602](https://github.com/onlooker-community/ecosystem/issues/602)) ([8dc2e03](https://github.com/onlooker-community/ecosystem/commit/8dc2e0383308a17fdb8f5752706bdc02ad43252c))

## [0.8.4](https://github.com/onlooker-community/ecosystem/compare/curator-v0.8.3...curator-v0.8.4) (2026-11-10)


### Performance Improvements

* answer config_get from a table the config load builds :card_index: ([#586](https://github.com/onlooker-community/ecosystem/issues/586)) ([34c8b93](https://github.com/onlooker-community/ecosystem/commit/34c8b93ddfc7565a1dfc5a857ea467a099fd3d9c))

## [0.8.3](https://github.com/onlooker-community/ecosystem/compare/curator-v0.8.2...curator-v0.8.3) (2026-11-09)


### Performance Improvements

* start fewer processes in the libs every hook loads :feather: ([#584](https://github.com/onlooker-community/ecosystem/issues/584)) ([dad527e](https://github.com/onlooker-community/ecosystem/commit/dad527ee3dd2b8b8bf95879939c36f9cc2c56fcc))

## [0.8.2](https://github.com/onlooker-community/ecosystem/compare/curator-v0.8.1...curator-v0.8.2) (2026-11-08)


### Bug Fixes

* **cartographer:** find global instruction files in CLAUDE_CONFIG_DIR :compass: ([#580](https://github.com/onlooker-community/ecosystem/issues/580)) ([c1b2759](https://github.com/onlooker-community/ecosystem/commit/c1b275902c025e49afb7d18de88578280a10dcf8))

## [0.8.1](https://github.com/onlooker-community/ecosystem/compare/curator-v0.8.0...curator-v0.8.1) (2026-11-08)


### Performance Improvements

* **emit:** find the emitter in one sort, not one per version :zap: ([#568](https://github.com/onlooker-community/ecosystem/issues/568)) ([2bc0d0e](https://github.com/onlooker-community/ecosystem/commit/2bc0d0eccef4ef3e5e56f1a9dc8f5fd844ab384c))

## [0.8.0](https://github.com/onlooker-community/ecosystem/compare/curator-v0.7.7...curator-v0.8.0) (2026-11-07)


### Features

* **hook-health:** record which kind of SessionStart a run was :mag: ([#566](https://github.com/onlooker-community/ecosystem/issues/566)) ([b2413cb](https://github.com/onlooker-community/ecosystem/commit/b2413cb670502823d8688ad27b0dbeb2cebef7f3))

## [0.7.7](https://github.com/onlooker-community/ecosystem/compare/curator-v0.7.6...curator-v0.7.7) (2026-11-06)


### Performance Improvements

* **curator:** stop the scan budget paying to read its own clock :stopwatch: ([#550](https://github.com/onlooker-community/ecosystem/issues/550)) ([fd6222c](https://github.com/onlooker-community/ecosystem/commit/fd6222cb6fcfd750bfa05bf990ab05f5221092cd))

## [0.7.6](https://github.com/onlooker-community/ecosystem/compare/curator-v0.7.5...curator-v0.7.6) (2026-11-05)


### Bug Fixes

* **curator:** resolve the fallback store under CLAUDE_CONFIG_DIR :compass: ([#542](https://github.com/onlooker-community/ecosystem/issues/542)) ([ca807c1](https://github.com/onlooker-community/ecosystem/commit/ca807c1aa27cbc794d2f513de0437abaa045af24))

## [0.7.5](https://github.com/onlooker-community/ecosystem/compare/curator-v0.7.4...curator-v0.7.5) (2026-11-03)


### Bug Fixes

* **curator:** scan in the background while the surfacer is off :zap: ([#537](https://github.com/onlooker-community/ecosystem/issues/537)) ([7abe2b1](https://github.com/onlooker-community/ecosystem/commit/7abe2b175696f6c40a2101bc74450acd7cb34330))

## [0.7.4](https://github.com/onlooker-community/ecosystem/compare/curator-v0.7.3...curator-v0.7.4) (2026-11-02)


### Bug Fixes

* **curator:** run the checks and quiet the noise :mute: ([#531](https://github.com/onlooker-community/ecosystem/issues/531)) ([7e8aa20](https://github.com/onlooker-community/ecosystem/commit/7e8aa20b44f8b53fa4be6f9580bf29cce8c332d5))

## [0.7.3](https://github.com/onlooker-community/ecosystem/compare/curator-v0.7.2...curator-v0.7.3) (2026-11-01)


### Bug Fixes

* **skills:** make skill shell blocks run from the tool shell :shell: ([#527](https://github.com/onlooker-community/ecosystem/issues/527)) ([dbbaee2](https://github.com/onlooker-community/ecosystem/commit/dbbaee23a28e1d6c3853b6b4d44ff00410503388))

## [0.7.2](https://github.com/onlooker-community/ecosystem/compare/curator-v0.7.1...curator-v0.7.2) (2026-10-26)


### Bug Fixes

* **plugins:** report failures as errored, not skipped :rotating_light: ([#501](https://github.com/onlooker-community/ecosystem/issues/501)) ([652685f](https://github.com/onlooker-community/ecosystem/commit/652685f062ebd916fd2d6dce9be2b09e9c3c6db9))

## [0.7.1](https://github.com/onlooker-community/ecosystem/compare/curator-v0.7.0...curator-v0.7.1) (2026-10-13)


### Performance Improvements

* **project-key:** try the fast hash tiers first :zap: ([#437](https://github.com/onlooker-community/ecosystem/issues/437)) ([9a5a3ab](https://github.com/onlooker-community/ecosystem/commit/9a5a3ab2eaeb2e00a4d16c50f39eb070ebf62e78))

## [0.7.0](https://github.com/onlooker-community/ecosystem/compare/curator-v0.6.2...curator-v0.7.0) (2026-10-12)


### Features

* **envelope:** attribute every event to a repository :world_map: ([#435](https://github.com/onlooker-community/ecosystem/issues/435)) ([ab3fe4d](https://github.com/onlooker-community/ecosystem/commit/ab3fe4d1fd2c6f11d1284a8515efed732ef2aafb))

## [0.6.2](https://github.com/onlooker-community/ecosystem/compare/curator-v0.6.1...curator-v0.6.2) (2026-10-11)


### Bug Fixes

* **plugins:** one project-key lib, not thirteen :detective: ([#432](https://github.com/onlooker-community/ecosystem/issues/432)) ([598b670](https://github.com/onlooker-community/ecosystem/commit/598b670195bc6e717f3172bd06c240a70b39ee73))

## [0.6.1](https://github.com/onlooker-community/ecosystem/compare/curator-v0.6.0...curator-v0.6.1) (2026-10-05)


### Bug Fixes

* **curator:** read the scan budget as an int, not a string :shield: ([#417](https://github.com/onlooker-community/ecosystem/issues/417)) ([4d04e3d](https://github.com/onlooker-community/ecosystem/commit/4d04e3dc36f914708ef3a015347488cd15c40bbc))

## [0.6.0](https://github.com/onlooker-community/ecosystem/compare/curator-v0.5.7...curator-v0.6.0) (2026-10-04)


### Features

* **config:** add a validating integer accessor :shield: ([#415](https://github.com/onlooker-community/ecosystem/issues/415)) ([879969e](https://github.com/onlooker-community/ecosystem/commit/879969ecc01cf1e293135d52c77aab4985575221))

## [0.5.7](https://github.com/onlooker-community/ecosystem/compare/curator-v0.5.6...curator-v0.5.7) (2026-10-03)


### Bug Fixes

* **curator:** find the memory store, and stop calling a failure ok :mag: ([#402](https://github.com/onlooker-community/ecosystem/issues/402)) ([5fba0ac](https://github.com/onlooker-community/ecosystem/commit/5fba0ac19aeea5d9625e94f6f773fffd4f0bf688))

## [0.5.6](https://github.com/onlooker-community/ecosystem/compare/curator-v0.5.5...curator-v0.5.6) (2026-09-22)


### Bug Fixes

* **hook-health:** stop a re-source relabeling lib_schema :relieved: ([#369](https://github.com/onlooker-community/ecosystem/issues/369)) ([ff2868f](https://github.com/onlooker-community/ecosystem/commit/ff2868f0f609ec29a1efcf665d873d0e5185ba82))

## [0.5.5](https://github.com/onlooker-community/ecosystem/compare/curator-v0.5.4...curator-v0.5.5) (2026-09-21)


### Bug Fixes

* **hook-health:** stop hooks/.. erasing the plugin name :label: ([#367](https://github.com/onlooker-community/ecosystem/issues/367)) ([90af8c1](https://github.com/onlooker-community/ecosystem/commit/90af8c19df9c3536695eaad585608a87a874947d))

## [0.5.4](https://github.com/onlooker-community/ecosystem/compare/curator-v0.5.3...curator-v0.5.4) (2026-09-20)


### Performance Improvements

* **librarian,curator:** batch the storage read :fast_forward: ([#356](https://github.com/onlooker-community/ecosystem/issues/356)) ([f56e793](https://github.com/onlooker-community/ecosystem/commit/f56e79315b0eb373fbeeefdf8067e71ceafb3b5f))

## [0.5.3](https://github.com/onlooker-community/ecosystem/compare/curator-v0.5.2...curator-v0.5.3) (2026-09-19)


### Bug Fixes

* **hook-health:** see the runs that die without a trap :footprints: ([#341](https://github.com/onlooker-community/ecosystem/issues/341)) ([92a1a59](https://github.com/onlooker-community/ecosystem/commit/92a1a59d26e571dd13698125346c9144766c23b6))
* **hook-health:** stop reading a killed hook as a healthy one :mag: ([#343](https://github.com/onlooker-community/ecosystem/issues/343)) ([6dfaaaf](https://github.com/onlooker-community/ecosystem/commit/6dfaaafe82c91e47606631f0675bba42f30b4230))

## [0.5.2](https://github.com/onlooker-community/ecosystem/compare/curator-v0.5.1...curator-v0.5.2) (2026-09-13)


### Bug Fixes

* **config:** resolve settings roots in the loader, not at call sites :compass: ([#327](https://github.com/onlooker-community/ecosystem/issues/327)) ([50c5687](https://github.com/onlooker-community/ecosystem/commit/50c56873299401296a6ba6436adba3d56477f331))

## [0.5.1](https://github.com/onlooker-community/ecosystem/compare/curator-v0.5.0...curator-v0.5.1) (2026-09-10)


### Bug Fixes

* **ecosystem:** let each hook keep its own name in the health log :mag: ([#309](https://github.com/onlooker-community/ecosystem/issues/309)) ([de701bf](https://github.com/onlooker-community/ecosystem/commit/de701bf958134709d0884aef018619c685b227de))

## [0.5.0](https://github.com/onlooker-community/ecosystem/compare/curator-v0.4.0...curator-v0.5.0) (2026-09-08)


### Features

* **ecosystem:** stamp the plugin version each session actually runs :mag: ([#305](https://github.com/onlooker-community/ecosystem/issues/305)) ([d58361d](https://github.com/onlooker-community/ecosystem/commit/d58361dbd22909d683087e1a0dde1d644cff6e42))

## [0.4.0](https://github.com/onlooker-community/ecosystem/compare/curator-v0.3.8...curator-v0.4.0) (2026-09-07)


### Features

* **hook-health:** let a record say which vendored copy wrote it :fingerprint: ([#290](https://github.com/onlooker-community/ecosystem/issues/290)) ([37bdbe5](https://github.com/onlooker-community/ecosystem/commit/37bdbe55ec5a01ece82c34dfc8ee95a6c2eda64b))

## [0.3.8](https://github.com/onlooker-community/ecosystem/compare/curator-v0.3.7...curator-v0.3.8) (2026-09-06)


### Bug Fixes

* **emit:** default the sink instead of falling silent :loud_sound: ([#278](https://github.com/onlooker-community/ecosystem/issues/278)) ([1f4c0f9](https://github.com/onlooker-community/ecosystem/commit/1f4c0f9849a03ea610ebba5718ab986cb122246e))

## [0.3.7](https://github.com/onlooker-community/ecosystem/compare/curator-v0.3.6...curator-v0.3.7) (2026-09-06)


### Bug Fixes

* **events:** emit through the newest ecosystem, not the first one listed :satellite: ([#276](https://github.com/onlooker-community/ecosystem/issues/276)) ([1b3541c](https://github.com/onlooker-community/ecosystem/commit/1b3541c8bbeaf9c00a992ee339e2a726fa9e087c))

## [0.3.6](https://github.com/onlooker-community/ecosystem/compare/curator-v0.3.5...curator-v0.3.6) (2026-09-06)


### Bug Fixes

* **emit:** stop doubling the path that silenced three plugins :relieved: ([#261](https://github.com/onlooker-community/ecosystem/issues/261)) ([ae9c6a8](https://github.com/onlooker-community/ecosystem/commit/ae9c6a8aca309737e03028d1182cf2d4dcf39acb))

## [0.3.5](https://github.com/onlooker-community/ecosystem/compare/curator-v0.3.4...curator-v0.3.5) (2026-09-05)


### Bug Fixes

* **hooks:** attribute nested sessions to their own id :straight_ruler: ([#252](https://github.com/onlooker-community/ecosystem/issues/252)) ([74b34ec](https://github.com/onlooker-community/ecosystem/commit/74b34ecdc038d1e90b7a236077601ea1b6ec9ee8))

## [0.3.4](https://github.com/onlooker-community/ecosystem/compare/curator-v0.3.3...curator-v0.3.4) (2026-09-03)


### Performance Improvements

* **clock:** stop paying python3 to ask what time it is :zap: ([#239](https://github.com/onlooker-community/ecosystem/issues/239)) ([2be081c](https://github.com/onlooker-community/ecosystem/commit/2be081c36ac7dd907ca55ce49bba51764aeb4396))

## [0.3.3](https://github.com/onlooker-community/ecosystem/compare/curator-v0.3.2...curator-v0.3.3) (2026-09-03)


### Bug Fixes

* **config:** honor CLAUDE_CONFIG_DIR for user settings :mag: ([#237](https://github.com/onlooker-community/ecosystem/issues/237)) ([057a40d](https://github.com/onlooker-community/ecosystem/commit/057a40d65d221dadef9d6fda235c87e032375235))
* **memory:** stop eval-expanding a path a cloned repo can set :lock: ([#236](https://github.com/onlooker-community/ecosystem/issues/236)) ([c5b238f](https://github.com/onlooker-community/ecosystem/commit/c5b238fb58e43fb8f350649d27c1fc1f6fcb4d89))

## [0.3.2](https://github.com/onlooker-community/ecosystem/compare/curator-v0.3.1...curator-v0.3.2) (2026-08-30)


### Bug Fixes

* **hook-health:** register before sourcing so spans are comparable :straight_ruler: ([#217](https://github.com/onlooker-community/ecosystem/issues/217)) ([20e620a](https://github.com/onlooker-community/ecosystem/commit/20e620a0aacf018993130e05749e8b4e6199726c))

## [0.3.1](https://github.com/onlooker-community/ecosystem/compare/curator-v0.3.0...curator-v0.3.1) (2026-08-30)


### Bug Fixes

* **hook-health:** make duration_ms mean what it claims :straight_ruler: ([#215](https://github.com/onlooker-community/ecosystem/issues/215)) ([0db5750](https://github.com/onlooker-community/ecosystem/commit/0db57505a8beb1fee915457875ed45018de0ec40))

## [0.3.0](https://github.com/onlooker-community/ecosystem/compare/curator-v0.2.5...curator-v0.3.0) (2026-08-29)


### Features

* **hook-health:** measure latency for every plugin hook :bar_chart: ([#213](https://github.com/onlooker-community/ecosystem/issues/213)) ([afcc9ff](https://github.com/onlooker-community/ecosystem/commit/afcc9ffebb206a78330f03a17f82b20198873c37))

## [0.2.5](https://github.com/onlooker-community/ecosystem/compare/curator-v0.2.4...curator-v0.2.5) (2026-08-29)


### Bug Fixes

* **plugins:** vendor config-loader.sh into every plugin :relieved: ([#209](https://github.com/onlooker-community/ecosystem/issues/209)) ([b23c291](https://github.com/onlooker-community/ecosystem/commit/b23c291a1283324171a6fd414a2ecc7b3e766eb4))

## [0.2.4](https://github.com/onlooker-community/ecosystem/compare/curator-v0.2.3...curator-v0.2.4) (2026-08-22)


### Bug Fixes

* **config:** let every config lib find the loader from its own path :broom: ([#198](https://github.com/onlooker-community/ecosystem/issues/198)) ([249fe41](https://github.com/onlooker-community/ecosystem/commit/249fe41bf191db48239c2028ba77a10b3dcb03af))

## [0.2.3](https://github.com/onlooker-community/ecosystem/compare/curator-v0.2.2...curator-v0.2.3) (2026-08-10)


### Bug Fixes

* make the local bats suite tell the truth :mag: ([#135](https://github.com/onlooker-community/ecosystem/issues/135)) ([f0763e0](https://github.com/onlooker-community/ecosystem/commit/f0763e09f3caf2d39c89f28befd12567af0af845))

## [0.2.2](https://github.com/onlooker-community/ecosystem/compare/curator-v0.2.1...curator-v0.2.2) (2026-08-02)


### Bug Fixes

* restore config convenience functions & refactor execution plugins to shared loader ([#128](https://github.com/onlooker-community/ecosystem/issues/128)) ([4b3660c](https://github.com/onlooker-community/ecosystem/commit/4b3660c5a8b234187ec1e71c37b63e6a3d305c98))

## [0.2.1](https://github.com/onlooker-community/ecosystem/compare/curator-v0.2.0...curator-v0.2.1) (2026-08-01)


### Bug Fixes

* **plugins:** glob-discover ecosystem root so sub-plugins work from cache :relieved: ([#110](https://github.com/onlooker-community/ecosystem/issues/110)) ([3639240](https://github.com/onlooker-community/ecosystem/commit/3639240383e1b820e5d8ea42639e0b863ef0d90e))

## [0.2.0](https://github.com/onlooker-community/ecosystem/compare/curator-v0.1.0...curator-v0.2.0) (2026-07-03)


### Features

* **plugins:** installation enables plugins — remove per-plugin 'enabled' config key ([#108](https://github.com/onlooker-community/ecosystem/issues/108)) ([45e4e6b](https://github.com/onlooker-community/ecosystem/commit/45e4e6bd29a0a7545dbd5007bf3f09600e1be391))

## [0.1.0](https://github.com/onlooker-community/ecosystem/compare/curator-v0.0.1...curator-v0.1.0) (2026-06-04)


### Features

* **curator:** introduce plugin with cheap-tier checks :microscope: ([#57](https://github.com/onlooker-community/ecosystem/issues/57)) ([7f9fa18](https://github.com/onlooker-community/ecosystem/commit/7f9fa18bbde29c8b5bd1eaad185bd4c5595a3762))

## Changelog
