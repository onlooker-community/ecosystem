# Changelog

## [0.9.10](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.9.9...bursar-v0.9.10) (2026-12-14)


### Bug Fixes

* **ecosystem:** rotate logs/ into monthly segments and expire them :scissors: ([#680](https://github.com/onlooker-community/ecosystem/issues/680)) ([4bea50b](https://github.com/onlooker-community/ecosystem/commit/4bea50b4407128e9995009e80e504e7417c0cf32))

## [0.9.9](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.9.8...bursar-v0.9.9) (2026-11-22)


### Bug Fixes

* write each event in one append so hooks can't tear it :scissors: ([#622](https://github.com/onlooker-community/ecosystem/issues/622)) ([f5e0d30](https://github.com/onlooker-community/ecosystem/commit/f5e0d30779cb3d6951234dd7a6a29f80c4c0e28d))

## [0.9.8](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.9.7...bursar-v0.9.8) (2026-11-21)


### Performance Improvements

* ask git only what SessionStart hooks don't already know :scissors: ([#617](https://github.com/onlooker-community/ecosystem/issues/617)) ([98b0fbf](https://github.com/onlooker-community/ecosystem/commit/98b0fbf79c44d46c31cb63251d037bc4cc64ccbe))

## [0.9.7](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.9.6...bursar-v0.9.7) (2026-11-21)


### Performance Improvements

* **bursar:** start 14 fewer processes before SessionStart returns :scissors: ([#615](https://github.com/onlooker-community/ecosystem/issues/615)) ([bd6bb51](https://github.com/onlooker-community/ecosystem/commit/bd6bb51556b33293c3df550e4c273a772ca53471))

## [0.9.6](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.9.5...bursar-v0.9.6) (2026-11-19)


### Bug Fixes

* **lock:** never vacate a live lock while breaking a stale one :lock: ([#614](https://github.com/onlooker-community/ecosystem/issues/614)) ([672fd89](https://github.com/onlooker-community/ecosystem/commit/672fd89b7298bb5f15fb9701676d973502410d7c))

## [0.9.5](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.9.4...bursar-v0.9.5) (2026-11-13)


### Performance Improvements

* parse each SessionStart payload once, and hash without cut :scissors: ([#602](https://github.com/onlooker-community/ecosystem/issues/602)) ([8dc2e03](https://github.com/onlooker-community/ecosystem/commit/8dc2e0383308a17fdb8f5752706bdc02ad43252c))

## [0.9.4](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.9.3...bursar-v0.9.4) (2026-11-10)


### Performance Improvements

* answer config_get from a table the config load builds :card_index: ([#586](https://github.com/onlooker-community/ecosystem/issues/586)) ([34c8b93](https://github.com/onlooker-community/ecosystem/commit/34c8b93ddfc7565a1dfc5a857ea467a099fd3d9c))

## [0.9.3](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.9.2...bursar-v0.9.3) (2026-11-09)


### Performance Improvements

* start fewer processes in the libs every hook loads :feather: ([#584](https://github.com/onlooker-community/ecosystem/issues/584)) ([dad527e](https://github.com/onlooker-community/ecosystem/commit/dad527ee3dd2b8b8bf95879939c36f9cc2c56fcc))

## [0.9.2](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.9.1...bursar-v0.9.2) (2026-11-08)


### Bug Fixes

* **cartographer:** find global instruction files in CLAUDE_CONFIG_DIR :compass: ([#580](https://github.com/onlooker-community/ecosystem/issues/580)) ([c1b2759](https://github.com/onlooker-community/ecosystem/commit/c1b275902c025e49afb7d18de88578280a10dcf8))

## [0.9.1](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.9.0...bursar-v0.9.1) (2026-11-08)


### Bug Fixes

* **bursar:** replay the sessions SessionEnd failed to record :recycle: ([#578](https://github.com/onlooker-community/ecosystem/issues/578)) ([0e50881](https://github.com/onlooker-community/ecosystem/commit/0e50881cf2b5ddb69ebeb2416e2dd8aa70de2e21))

## [0.9.0](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.8.2...bursar-v0.9.0) (2026-11-07)


### Features

* **hook-health:** record which kind of SessionStart a run was :mag: ([#566](https://github.com/onlooker-community/ecosystem/issues/566)) ([b2413cb](https://github.com/onlooker-community/ecosystem/commit/b2413cb670502823d8688ad27b0dbeb2cebef7f3))

## [0.8.2](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.8.1...bursar-v0.8.2) (2026-11-01)


### Bug Fixes

* **skills:** make skill shell blocks run from the tool shell :shell: ([#527](https://github.com/onlooker-community/ecosystem/issues/527)) ([dbbaee2](https://github.com/onlooker-community/ecosystem/commit/dbbaee23a28e1d6c3853b6b4d44ff00410503388))

## [0.8.1](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.8.0...bursar-v0.8.1) (2026-10-13)


### Performance Improvements

* **project-key:** try the fast hash tiers first :zap: ([#437](https://github.com/onlooker-community/ecosystem/issues/437)) ([9a5a3ab](https://github.com/onlooker-community/ecosystem/commit/9a5a3ab2eaeb2e00a4d16c50f39eb070ebf62e78))

## [0.8.0](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.7.1...bursar-v0.8.0) (2026-10-12)


### Features

* **envelope:** attribute every event to a repository :world_map: ([#435](https://github.com/onlooker-community/ecosystem/issues/435)) ([ab3fe4d](https://github.com/onlooker-community/ecosystem/commit/ab3fe4d1fd2c6f11d1284a8515efed732ef2aafb))

## [0.7.1](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.7.0...bursar-v0.7.1) (2026-10-11)


### Bug Fixes

* **plugins:** one project-key lib, not thirteen :detective: ([#432](https://github.com/onlooker-community/ecosystem/issues/432)) ([598b670](https://github.com/onlooker-community/ecosystem/commit/598b670195bc6e717f3172bd06c240a70b39ee73))

## [0.7.0](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.6.6...bursar-v0.7.0) (2026-10-04)


### Features

* **config:** add a validating integer accessor :shield: ([#415](https://github.com/onlooker-community/ecosystem/issues/415)) ([879969e](https://github.com/onlooker-community/ecosystem/commit/879969ecc01cf1e293135d52c77aab4985575221))

## [0.6.6](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.6.5...bursar-v0.6.6) (2026-09-22)


### Bug Fixes

* **hook-health:** stop a re-source relabeling lib_schema :relieved: ([#369](https://github.com/onlooker-community/ecosystem/issues/369)) ([ff2868f](https://github.com/onlooker-community/ecosystem/commit/ff2868f0f609ec29a1efcf665d873d0e5185ba82))

## [0.6.5](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.6.4...bursar-v0.6.5) (2026-09-21)


### Bug Fixes

* **hook-health:** stop hooks/.. erasing the plugin name :label: ([#367](https://github.com/onlooker-community/ecosystem/issues/367)) ([90af8c1](https://github.com/onlooker-community/ecosystem/commit/90af8c19df9c3536695eaad585608a87a874947d))

## [0.6.4](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.6.3...bursar-v0.6.4) (2026-09-19)


### Performance Improvements

* **bursar:** stop reading the whole event log to find nothing :fast_forward: ([#350](https://github.com/onlooker-community/ecosystem/issues/350)) ([122386b](https://github.com/onlooker-community/ecosystem/commit/122386b7601eebda1e90350a4cff3997ca8f8a56))

## [0.6.3](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.6.2...bursar-v0.6.3) (2026-09-19)


### Bug Fixes

* **hook-health:** see the runs that die without a trap :footprints: ([#341](https://github.com/onlooker-community/ecosystem/issues/341)) ([92a1a59](https://github.com/onlooker-community/ecosystem/commit/92a1a59d26e571dd13698125346c9144766c23b6))
* **hook-health:** stop reading a killed hook as a healthy one :mag: ([#343](https://github.com/onlooker-community/ecosystem/issues/343)) ([6dfaaaf](https://github.com/onlooker-community/ecosystem/commit/6dfaaafe82c91e47606631f0675bba42f30b4230))

## [0.6.2](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.6.1...bursar-v0.6.2) (2026-09-13)


### Bug Fixes

* **config:** resolve settings roots in the loader, not at call sites :compass: ([#327](https://github.com/onlooker-community/ecosystem/issues/327)) ([50c5687](https://github.com/onlooker-community/ecosystem/commit/50c56873299401296a6ba6436adba3d56477f331))

## [0.6.1](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.6.0...bursar-v0.6.1) (2026-09-10)


### Bug Fixes

* **ecosystem:** let each hook keep its own name in the health log :mag: ([#309](https://github.com/onlooker-community/ecosystem/issues/309)) ([de701bf](https://github.com/onlooker-community/ecosystem/commit/de701bf958134709d0884aef018619c685b227de))

## [0.6.0](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.5.0...bursar-v0.6.0) (2026-09-08)


### Features

* **ecosystem:** stamp the plugin version each session actually runs :mag: ([#305](https://github.com/onlooker-community/ecosystem/issues/305)) ([d58361d](https://github.com/onlooker-community/ecosystem/commit/d58361dbd22909d683087e1a0dde1d644cff6e42))

## [0.5.0](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.4.7...bursar-v0.5.0) (2026-09-07)


### Features

* **hook-health:** let a record say which vendored copy wrote it :fingerprint: ([#290](https://github.com/onlooker-community/ecosystem/issues/290)) ([37bdbe5](https://github.com/onlooker-community/ecosystem/commit/37bdbe55ec5a01ece82c34dfc8ee95a6c2eda64b))

## [0.4.7](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.4.6...bursar-v0.4.7) (2026-09-06)


### Bug Fixes

* **events:** emit through the newest ecosystem, not the first one listed :satellite: ([#276](https://github.com/onlooker-community/ecosystem/issues/276)) ([1b3541c](https://github.com/onlooker-community/ecosystem/commit/1b3541c8bbeaf9c00a992ee339e2a726fa9e087c))

## [0.4.6](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.4.5...bursar-v0.4.6) (2026-09-05)


### Bug Fixes

* **hooks:** attribute nested sessions to their own id :straight_ruler: ([#252](https://github.com/onlooker-community/ecosystem/issues/252)) ([74b34ec](https://github.com/onlooker-community/ecosystem/commit/74b34ecdc038d1e90b7a236077601ea1b6ec9ee8))

## [0.4.5](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.4.4...bursar-v0.4.5) (2026-09-03)


### Performance Improvements

* **clock:** stop paying python3 to ask what time it is :zap: ([#239](https://github.com/onlooker-community/ecosystem/issues/239)) ([2be081c](https://github.com/onlooker-community/ecosystem/commit/2be081c36ac7dd907ca55ce49bba51764aeb4396))

## [0.4.4](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.4.3...bursar-v0.4.4) (2026-09-03)


### Bug Fixes

* **config:** honor CLAUDE_CONFIG_DIR for user settings :mag: ([#237](https://github.com/onlooker-community/ecosystem/issues/237)) ([057a40d](https://github.com/onlooker-community/ecosystem/commit/057a40d65d221dadef9d6fda235c87e032375235))

## [0.4.3](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.4.2...bursar-v0.4.3) (2026-09-02)


### Bug Fixes

* **lock:** break the abandoned locks reclamation was built for :relieved: ([#233](https://github.com/onlooker-community/ecosystem/issues/233)) ([887e227](https://github.com/onlooker-community/ecosystem/commit/887e227c7f68c379e1ade239e9e9e322e7b2ce35))

## [0.4.2](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.4.1...bursar-v0.4.2) (2026-09-01)


### Bug Fixes

* **lock:** reclaim a lock whose holder was killed :relieved: ([#227](https://github.com/onlooker-community/ecosystem/issues/227)) ([32bde03](https://github.com/onlooker-community/ecosystem/commit/32bde034bbb70d5f85120abceea2cfa337526d12))

## [0.4.1](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.4.0...bursar-v0.4.1) (2026-08-30)


### Bug Fixes

* **hook-health:** make duration_ms mean what it claims :straight_ruler: ([#215](https://github.com/onlooker-community/ecosystem/issues/215)) ([0db5750](https://github.com/onlooker-community/ecosystem/commit/0db57505a8beb1fee915457875ed45018de0ec40))

## [0.4.0](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.3.2...bursar-v0.4.0) (2026-08-29)


### Features

* **hook-health:** measure latency for every plugin hook :bar_chart: ([#213](https://github.com/onlooker-community/ecosystem/issues/213)) ([afcc9ff](https://github.com/onlooker-community/ecosystem/commit/afcc9ffebb206a78330f03a17f82b20198873c37))

## [0.3.2](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.3.1...bursar-v0.3.2) (2026-08-29)


### Bug Fixes

* **plugins:** vendor config-loader.sh into every plugin :relieved: ([#209](https://github.com/onlooker-community/ecosystem/issues/209)) ([b23c291](https://github.com/onlooker-community/ecosystem/commit/b23c291a1283324171a6fd414a2ecc7b3e766eb4))

## [0.3.1](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.3.0...bursar-v0.3.1) (2026-08-22)


### Bug Fixes

* **config:** let every config lib find the loader from its own path :broom: ([#198](https://github.com/onlooker-community/ecosystem/issues/198)) ([249fe41](https://github.com/onlooker-community/ecosystem/commit/249fe41bf191db48239c2028ba77a10b3dcb03af))

## [0.3.0](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.2.2...bursar-v0.3.0) (2026-08-02)


### Features

* **config:** add shared config loader supporting all five settings layers :sparkles: ([#123](https://github.com/onlooker-community/ecosystem/issues/123)) ([c048b76](https://github.com/onlooker-community/ecosystem/commit/c048b76bee2b39abeb7f1af77181191dd48f9cf5))


### Bug Fixes

* **hooks:** prevent SessionEnd timeouts causing breadcrumb accumulation ([#121](https://github.com/onlooker-community/ecosystem/issues/121)) ([3c7a409](https://github.com/onlooker-community/ecosystem/commit/3c7a40937aa3ea8c1db85dd0bb3fcc22589bbb49))

## [0.2.2](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.2.1...bursar-v0.2.2) (2026-08-02)


### Bug Fixes

* librarian conflict detection + bursar rollup lock timeout ([#117](https://github.com/onlooker-community/ecosystem/issues/117)) ([16180a2](https://github.com/onlooker-community/ecosystem/commit/16180a210a6f0561c09b77a2b102849f63f1e730))

## [0.2.1](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.2.0...bursar-v0.2.1) (2026-08-01)


### Bug Fixes

* **plugins:** glob-discover ecosystem root so sub-plugins work from cache :relieved: ([#110](https://github.com/onlooker-community/ecosystem/issues/110)) ([3639240](https://github.com/onlooker-community/ecosystem/commit/3639240383e1b820e5d8ea42639e0b863ef0d90e))

## [0.2.0](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.1.1...bursar-v0.2.0) (2026-07-03)


### Features

* **plugins:** installation enables plugins — remove per-plugin 'enabled' config key ([#108](https://github.com/onlooker-community/ecosystem/issues/108)) ([45e4e6b](https://github.com/onlooker-community/ecosystem/commit/45e4e6bd29a0a7545dbd5007bf3f09600e1be391))

## [0.1.1](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.1.0...bursar-v0.1.1) (2026-06-24)


### Performance Improvements

* **bursar:** collapse process forks in SessionEnd hot path :relieved: ([#101](https://github.com/onlooker-community/ecosystem/issues/101)) ([7a426fe](https://github.com/onlooker-community/ecosystem/commit/7a426fe359785eca35ea1ad61523b05fda79e0da))

## [0.1.0](https://github.com/onlooker-community/ecosystem/compare/bursar-v0.0.1...bursar-v0.1.0) (2026-06-12)


### Features

* **bursar:** introduce multi-session budget rollup plugin ([#81](https://github.com/onlooker-community/ecosystem/issues/81)) ([b11e687](https://github.com/onlooker-community/ecosystem/commit/b11e687744bab70a94025c46c4aaa58fb7ea97f4))

## Changelog
