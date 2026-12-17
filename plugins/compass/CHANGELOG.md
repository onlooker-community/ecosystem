# Changelog

## [0.11.0](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.14...compass-v0.11.0) (2026-12-17)


### Features

* record the tokens of every plugin model call :abacus: ([#703](https://github.com/onlooker-community/ecosystem/issues/703)) ([3c0516b](https://github.com/onlooker-community/ecosystem/commit/3c0516b5470f6438fd8c840f8a3e9d0d6ed61fc4))

## [0.10.14](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.13...compass-v0.10.14) (2026-12-15)


### Bug Fixes

* stop shipping config keys that no code acts on :broom: ([#690](https://github.com/onlooker-community/ecosystem/issues/690)) ([07bc978](https://github.com/onlooker-community/ecosystem/commit/07bc978813a799625de81f9ad469a3da3164525e))

## [0.10.13](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.12...compass-v0.10.13) (2026-12-14)


### Bug Fixes

* **compass:** judge the write the person asked for :compass: ([#684](https://github.com/onlooker-community/ecosystem/issues/684)) ([355e401](https://github.com/onlooker-community/ecosystem/commit/355e401b932aa7203f422fc567e645d013471e51))

## [0.10.12](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.11...compass-v0.10.12) (2026-12-12)


### Bug Fixes

* **compass:** let the evaluator see what the user asked for :compass: ([#669](https://github.com/onlooker-community/ecosystem/issues/669)) ([faee7a4](https://github.com/onlooker-community/ecosystem/commit/faee7a443f1a4fe1ef8239bb8983e2ecdf5053cf))

## [0.10.11](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.10...compass-v0.10.11) (2026-12-12)


### Bug Fixes

* **compass:** stop counting quoted text as a write :speech_balloon: ([#667](https://github.com/onlooker-community/ecosystem/issues/667)) ([122864b](https://github.com/onlooker-community/ecosystem/commit/122864b6ada1d82fd2e69e50d59ec438e55cdd0d))

## [0.10.10](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.9...compass-v0.10.10) (2026-12-11)


### Bug Fixes

* **compass:** let the evaluator see the write it is judging :eyeglasses: ([#661](https://github.com/onlooker-community/ecosystem/issues/661)) ([d244050](https://github.com/onlooker-community/ecosystem/commit/d2440507aaafb45635e7b2e22cb66f3d5ed8d26e))

## [0.10.9](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.8...compass-v0.10.9) (2026-12-10)


### Bug Fixes

* **compass:** cap the evaluator's excerpt as a whole, not per line :scissors: ([#659](https://github.com/onlooker-community/ecosystem/issues/659)) ([faa7fbb](https://github.com/onlooker-community/ecosystem/commit/faa7fbb5c52b4607cac2daf915d7b9dbe78f6b76))

## [0.10.8](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.7...compass-v0.10.8) (2026-12-09)


### Bug Fixes

* **plugins:** run the session's claude, and say why it failed :mag: ([#655](https://github.com/onlooker-community/ecosystem/issues/655)) ([15c0476](https://github.com/onlooker-community/ecosystem/commit/15c0476ff2c365b3979943d5f894e040f79f1a65))

## [0.10.7](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.6...compass-v0.10.7) (2026-12-06)


### Bug Fixes

* **compass:** finish checks in time and let read-only Bash through :compass: ([#647](https://github.com/onlooker-community/ecosystem/issues/647)) ([3919d5c](https://github.com/onlooker-community/ecosystem/commit/3919d5cb08ffc33f3b6dd8ef289ac055a30a0c24))

## [0.10.6](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.5...compass-v0.10.6) (2026-11-22)


### Bug Fixes

* write each event in one append so hooks can't tear it :scissors: ([#622](https://github.com/onlooker-community/ecosystem/issues/622)) ([f5e0d30](https://github.com/onlooker-community/ecosystem/commit/f5e0d30779cb3d6951234dd7a6a29f80c4c0e28d))

## [0.10.5](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.4...compass-v0.10.5) (2026-11-21)


### Performance Improvements

* ask git only what SessionStart hooks don't already know :scissors: ([#617](https://github.com/onlooker-community/ecosystem/issues/617)) ([98b0fbf](https://github.com/onlooker-community/ecosystem/commit/98b0fbf79c44d46c31cb63251d037bc4cc64ccbe))

## [0.10.4](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.3...compass-v0.10.4) (2026-11-13)


### Performance Improvements

* parse each SessionStart payload once, and hash without cut :scissors: ([#602](https://github.com/onlooker-community/ecosystem/issues/602)) ([8dc2e03](https://github.com/onlooker-community/ecosystem/commit/8dc2e0383308a17fdb8f5752706bdc02ad43252c))

## [0.10.3](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.2...compass-v0.10.3) (2026-11-10)


### Performance Improvements

* answer config_get from a table the config load builds :card_index: ([#586](https://github.com/onlooker-community/ecosystem/issues/586)) ([34c8b93](https://github.com/onlooker-community/ecosystem/commit/34c8b93ddfc7565a1dfc5a857ea467a099fd3d9c))

## [0.10.2](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.1...compass-v0.10.2) (2026-11-09)


### Performance Improvements

* start fewer processes in the libs every hook loads :feather: ([#584](https://github.com/onlooker-community/ecosystem/issues/584)) ([dad527e](https://github.com/onlooker-community/ecosystem/commit/dad527ee3dd2b8b8bf95879939c36f9cc2c56fcc))

## [0.10.1](https://github.com/onlooker-community/ecosystem/compare/compass-v0.10.0...compass-v0.10.1) (2026-11-08)


### Bug Fixes

* **cartographer:** find global instruction files in CLAUDE_CONFIG_DIR :compass: ([#580](https://github.com/onlooker-community/ecosystem/issues/580)) ([c1b2759](https://github.com/onlooker-community/ecosystem/commit/c1b275902c025e49afb7d18de88578280a10dcf8))

## [0.10.0](https://github.com/onlooker-community/ecosystem/compare/compass-v0.9.5...compass-v0.10.0) (2026-11-07)


### Features

* **hook-health:** record which kind of SessionStart a run was :mag: ([#566](https://github.com/onlooker-community/ecosystem/issues/566)) ([b2413cb](https://github.com/onlooker-community/ecosystem/commit/b2413cb670502823d8688ad27b0dbeb2cebef7f3))

## [0.9.5](https://github.com/onlooker-community/ecosystem/compare/compass-v0.9.4...compass-v0.9.5) (2026-11-01)


### Bug Fixes

* **skills:** make skill shell blocks run from the tool shell :shell: ([#527](https://github.com/onlooker-community/ecosystem/issues/527)) ([dbbaee2](https://github.com/onlooker-community/ecosystem/commit/dbbaee23a28e1d6c3853b6b4d44ff00410503388))

## [0.9.4](https://github.com/onlooker-community/ecosystem/compare/compass-v0.9.3...compass-v0.9.4) (2026-10-26)


### Bug Fixes

* **plugins:** report failures as errored, not skipped :rotating_light: ([#501](https://github.com/onlooker-community/ecosystem/issues/501)) ([652685f](https://github.com/onlooker-community/ecosystem/commit/652685f062ebd916fd2d6dce9be2b09e9c3c6db9))

## [0.9.3](https://github.com/onlooker-community/ecosystem/compare/compass-v0.9.2...compass-v0.9.3) (2026-10-25)


### Bug Fixes

* **plugins:** run every nested claude -p with hooks off :scissors: ([#494](https://github.com/onlooker-community/ecosystem/issues/494)) ([c6f4123](https://github.com/onlooker-community/ecosystem/commit/c6f4123f56ba63ff72bf2d17ac6b91fca4e5e349))

## [0.9.2](https://github.com/onlooker-community/ecosystem/compare/compass-v0.9.1...compass-v0.9.2) (2026-10-09)


### Bug Fixes

* **compass:** validate the model's reply before awk sees it :detective: ([#427](https://github.com/onlooker-community/ecosystem/issues/427)) ([a18f87f](https://github.com/onlooker-community/ecosystem/commit/a18f87fcf84790897babb8cdadd8a479ee8c53e7))

## [0.9.1](https://github.com/onlooker-community/ecosystem/compare/compass-v0.9.0...compass-v0.9.1) (2026-10-09)


### Bug Fixes

* **compass:** read config ints as ints :checkered_flag: ([#424](https://github.com/onlooker-community/ecosystem/issues/424)) ([4505b64](https://github.com/onlooker-community/ecosystem/commit/4505b645c7cf165e394e7da2f62b79fbb8d0ec84))

## [0.9.0](https://github.com/onlooker-community/ecosystem/compare/compass-v0.8.3...compass-v0.9.0) (2026-10-04)


### Features

* **config:** add a validating integer accessor :shield: ([#415](https://github.com/onlooker-community/ecosystem/issues/415)) ([879969e](https://github.com/onlooker-community/ecosystem/commit/879969ecc01cf1e293135d52c77aab4985575221))

## [0.8.3](https://github.com/onlooker-community/ecosystem/compare/compass-v0.8.2...compass-v0.8.3) (2026-09-22)


### Bug Fixes

* **hook-health:** stop a re-source relabeling lib_schema :relieved: ([#369](https://github.com/onlooker-community/ecosystem/issues/369)) ([ff2868f](https://github.com/onlooker-community/ecosystem/commit/ff2868f0f609ec29a1efcf665d873d0e5185ba82))

## [0.8.2](https://github.com/onlooker-community/ecosystem/compare/compass-v0.8.1...compass-v0.8.2) (2026-09-21)


### Bug Fixes

* **hook-health:** stop hooks/.. erasing the plugin name :label: ([#367](https://github.com/onlooker-community/ecosystem/issues/367)) ([90af8c1](https://github.com/onlooker-community/ecosystem/commit/90af8c19df9c3536695eaad585608a87a874947d))

## [0.8.1](https://github.com/onlooker-community/ecosystem/compare/compass-v0.8.0...compass-v0.8.1) (2026-09-19)


### Bug Fixes

* **hook-health:** see the runs that die without a trap :footprints: ([#341](https://github.com/onlooker-community/ecosystem/issues/341)) ([92a1a59](https://github.com/onlooker-community/ecosystem/commit/92a1a59d26e571dd13698125346c9144766c23b6))
* **hook-health:** stop reading a killed hook as a healthy one :mag: ([#343](https://github.com/onlooker-community/ecosystem/issues/343)) ([6dfaaaf](https://github.com/onlooker-community/ecosystem/commit/6dfaaafe82c91e47606631f0675bba42f30b4230))

## [0.8.0](https://github.com/onlooker-community/ecosystem/compare/compass-v0.7.3...compass-v0.8.0) (2026-09-15)


### Features

* **plugins:** emit the decisions the schema can now express :satellite: ([#329](https://github.com/onlooker-community/ecosystem/issues/329)) ([675ebde](https://github.com/onlooker-community/ecosystem/commit/675ebde1707150d892a52e3612cd993d80681f56))

## [0.7.3](https://github.com/onlooker-community/ecosystem/compare/compass-v0.7.2...compass-v0.7.3) (2026-09-13)


### Bug Fixes

* **config:** resolve settings roots in the loader, not at call sites :compass: ([#327](https://github.com/onlooker-community/ecosystem/issues/327)) ([50c5687](https://github.com/onlooker-community/ecosystem/commit/50c56873299401296a6ba6436adba3d56477f331))

## [0.7.2](https://github.com/onlooker-community/ecosystem/compare/compass-v0.7.1...compass-v0.7.2) (2026-09-10)


### Bug Fixes

* **ecosystem:** let each hook keep its own name in the health log :mag: ([#309](https://github.com/onlooker-community/ecosystem/issues/309)) ([de701bf](https://github.com/onlooker-community/ecosystem/commit/de701bf958134709d0884aef018619c685b227de))

## [0.7.1](https://github.com/onlooker-community/ecosystem/compare/compass-v0.7.0...compass-v0.7.1) (2026-09-09)


### Bug Fixes

* **compass:** stop the gate stranding the session it guards :relieved: ([#307](https://github.com/onlooker-community/ecosystem/issues/307)) ([ee5b80d](https://github.com/onlooker-community/ecosystem/commit/ee5b80df93ed9c9e50274c19d8dcdbe228c46fc6))

## [0.7.0](https://github.com/onlooker-community/ecosystem/compare/compass-v0.6.0...compass-v0.7.0) (2026-09-08)


### Features

* **ecosystem:** stamp the plugin version each session actually runs :mag: ([#305](https://github.com/onlooker-community/ecosystem/issues/305)) ([d58361d](https://github.com/onlooker-community/ecosystem/commit/d58361dbd22909d683087e1a0dde1d644cff6e42))

## [0.6.0](https://github.com/onlooker-community/ecosystem/compare/compass-v0.5.4...compass-v0.6.0) (2026-09-07)


### Features

* **hook-health:** let a record say which vendored copy wrote it :fingerprint: ([#290](https://github.com/onlooker-community/ecosystem/issues/290)) ([37bdbe5](https://github.com/onlooker-community/ecosystem/commit/37bdbe55ec5a01ece82c34dfc8ee95a6c2eda64b))

## [0.5.4](https://github.com/onlooker-community/ecosystem/compare/compass-v0.5.3...compass-v0.5.4) (2026-09-06)


### Bug Fixes

* **events:** emit through the newest ecosystem, not the first one listed :satellite: ([#276](https://github.com/onlooker-community/ecosystem/issues/276)) ([1b3541c](https://github.com/onlooker-community/ecosystem/commit/1b3541c8bbeaf9c00a992ee339e2a726fa9e087c))

## [0.5.3](https://github.com/onlooker-community/ecosystem/compare/compass-v0.5.2...compass-v0.5.3) (2026-09-05)


### Bug Fixes

* **hooks:** attribute nested sessions to their own id :straight_ruler: ([#252](https://github.com/onlooker-community/ecosystem/issues/252)) ([74b34ec](https://github.com/onlooker-community/ecosystem/commit/74b34ecdc038d1e90b7a236077601ea1b6ec9ee8))

## [0.5.2](https://github.com/onlooker-community/ecosystem/compare/compass-v0.5.1...compass-v0.5.2) (2026-09-03)


### Bug Fixes

* **config:** honor CLAUDE_CONFIG_DIR for user settings :mag: ([#237](https://github.com/onlooker-community/ecosystem/issues/237)) ([057a40d](https://github.com/onlooker-community/ecosystem/commit/057a40d65d221dadef9d6fda235c87e032375235))

## [0.5.1](https://github.com/onlooker-community/ecosystem/compare/compass-v0.5.0...compass-v0.5.1) (2026-08-30)


### Bug Fixes

* **hook-health:** make duration_ms mean what it claims :straight_ruler: ([#215](https://github.com/onlooker-community/ecosystem/issues/215)) ([0db5750](https://github.com/onlooker-community/ecosystem/commit/0db57505a8beb1fee915457875ed45018de0ec40))

## [0.5.0](https://github.com/onlooker-community/ecosystem/compare/compass-v0.4.4...compass-v0.5.0) (2026-08-29)


### Features

* **hook-health:** measure latency for every plugin hook :bar_chart: ([#213](https://github.com/onlooker-community/ecosystem/issues/213)) ([afcc9ff](https://github.com/onlooker-community/ecosystem/commit/afcc9ffebb206a78330f03a17f82b20198873c37))

## [0.4.4](https://github.com/onlooker-community/ecosystem/compare/compass-v0.4.3...compass-v0.4.4) (2026-08-29)


### Bug Fixes

* **gates:** emit the documented permissionDecision deny shape :shield: ([#211](https://github.com/onlooker-community/ecosystem/issues/211)) ([c68e758](https://github.com/onlooker-community/ecosystem/commit/c68e758c48fbfe1359435ef7143724e3686968e2))

## [0.4.3](https://github.com/onlooker-community/ecosystem/compare/compass-v0.4.2...compass-v0.4.3) (2026-08-29)


### Bug Fixes

* **plugins:** vendor config-loader.sh into every plugin :relieved: ([#209](https://github.com/onlooker-community/ecosystem/issues/209)) ([b23c291](https://github.com/onlooker-community/ecosystem/commit/b23c291a1283324171a6fd414a2ecc7b3e766eb4))

## [0.4.2](https://github.com/onlooker-community/ecosystem/compare/compass-v0.4.1...compass-v0.4.2) (2026-08-22)


### Bug Fixes

* **config:** let every config lib find the loader from its own path :broom: ([#198](https://github.com/onlooker-community/ecosystem/issues/198)) ([249fe41](https://github.com/onlooker-community/ecosystem/commit/249fe41bf191db48239c2028ba77a10b3dcb03af))

## [0.4.1](https://github.com/onlooker-community/ecosystem/compare/compass-v0.4.0...compass-v0.4.1) (2026-08-01)


### Bug Fixes

* **plugins:** glob-discover ecosystem root so sub-plugins work from cache :relieved: ([#110](https://github.com/onlooker-community/ecosystem/issues/110)) ([3639240](https://github.com/onlooker-community/ecosystem/commit/3639240383e1b820e5d8ea42639e0b863ef0d90e))

## [0.4.0](https://github.com/onlooker-community/ecosystem/compare/compass-v0.3.0...compass-v0.4.0) (2026-07-03)


### Features

* **plugins:** installation enables plugins — remove per-plugin 'enabled' config key ([#108](https://github.com/onlooker-community/ecosystem/issues/108)) ([45e4e6b](https://github.com/onlooker-community/ecosystem/commit/45e4e6bd29a0a7545dbd5007bf3f09600e1be391))

## [0.3.0](https://github.com/onlooker-community/ecosystem/compare/compass-v0.2.1...compass-v0.3.0) (2026-06-15)


### Features

* **inspector:** ship the per-edit lint/typecheck plugin ([#88](https://github.com/onlooker-community/ecosystem/issues/88)) ([2018243](https://github.com/onlooker-community/ecosystem/commit/201824384abd6a4fc5f4395266924aa413a2ffd1))

## [0.2.1](https://github.com/onlooker-community/ecosystem/compare/compass-v0.2.0...compass-v0.2.1) (2026-06-12)


### Bug Fixes

* **compass:** resolve MultiEdit file path from the top-level field ([#85](https://github.com/onlooker-community/ecosystem/issues/85)) ([468abaa](https://github.com/onlooker-community/ecosystem/commit/468abaaad4bef59fe4308bd8887dfcf6d633921a))

## [0.2.0](https://github.com/onlooker-community/ecosystem/compare/compass-v0.1.0...compass-v0.2.0) (2026-06-01)


### Features

* **compass:** pre-write intent clarity gate plugin :compass: ([#47](https://github.com/onlooker-community/ecosystem/issues/47)) ([144c2ef](https://github.com/onlooker-community/ecosystem/commit/144c2ef44d28bab3dcec14a9eace7ec76470d090))
