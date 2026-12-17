# Changelog

## [0.11.0](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.13...archivist-v0.11.0) (2026-12-17)


### Features

* record the tokens of every plugin model call :abacus: ([#703](https://github.com/onlooker-community/ecosystem/issues/703)) ([3c0516b](https://github.com/onlooker-community/ecosystem/commit/3c0516b5470f6438fd8c840f8a3e9d0d6ed61fc4))

## [0.10.13](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.12...archivist-v0.10.13) (2026-12-15)


### Bug Fixes

* stop shipping config keys that no code acts on :broom: ([#690](https://github.com/onlooker-community/ecosystem/issues/690)) ([07bc978](https://github.com/onlooker-community/ecosystem/commit/07bc978813a799625de81f9ad469a3da3164525e))

## [0.10.12](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.11...archivist-v0.10.12) (2026-12-09)


### Bug Fixes

* **plugins:** run the session's claude, and say why it failed :mag: ([#655](https://github.com/onlooker-community/ecosystem/issues/655)) ([15c0476](https://github.com/onlooker-community/ecosystem/commit/15c0476ff2c365b3979943d5f894e040f79f1a65))

## [0.10.11](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.10...archivist-v0.10.11) (2026-12-06)


### Bug Fixes

* **plugins:** give every nested claude call only its prompt :shushing_face: ([#649](https://github.com/onlooker-community/ecosystem/issues/649)) ([fe66c42](https://github.com/onlooker-community/ecosystem/commit/fe66c4256eebc9f04c406b148610aefc47f4c3e5))

## [0.10.10](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.9...archivist-v0.10.10) (2026-11-22)


### Bug Fixes

* write each event in one append so hooks can't tear it :scissors: ([#622](https://github.com/onlooker-community/ecosystem/issues/622)) ([f5e0d30](https://github.com/onlooker-community/ecosystem/commit/f5e0d30779cb3d6951234dd7a6a29f80c4c0e28d))

## [0.10.9](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.8...archivist-v0.10.9) (2026-11-21)


### Performance Improvements

* ask git only what SessionStart hooks don't already know :scissors: ([#617](https://github.com/onlooker-community/ecosystem/issues/617)) ([98b0fbf](https://github.com/onlooker-community/ecosystem/commit/98b0fbf79c44d46c31cb63251d037bc4cc64ccbe))

## [0.10.8](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.7...archivist-v0.10.8) (2026-11-13)


### Performance Improvements

* parse each SessionStart payload once, and hash without cut :scissors: ([#602](https://github.com/onlooker-community/ecosystem/issues/602)) ([8dc2e03](https://github.com/onlooker-community/ecosystem/commit/8dc2e0383308a17fdb8f5752706bdc02ad43252c))

## [0.10.7](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.6...archivist-v0.10.7) (2026-11-13)


### Bug Fixes

* **archivist:** warm the inject cache where its artifacts are written :fire: ([#600](https://github.com/onlooker-community/ecosystem/issues/600)) ([815b9d1](https://github.com/onlooker-community/ecosystem/commit/815b9d11b616555b9187e84ecd98b034346895d4))

## [0.10.6](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.5...archivist-v0.10.6) (2026-11-10)


### Bug Fixes

* **archivist:** answer SessionStart from a cached injection :ice_cube: ([#590](https://github.com/onlooker-community/ecosystem/issues/590)) ([f2afa32](https://github.com/onlooker-community/ecosystem/commit/f2afa329679483b606c2ee443c15453496e66767))

## [0.10.5](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.4...archivist-v0.10.5) (2026-11-10)


### Bug Fixes

* **archivist:** mine commits off the SessionEnd clock :door: ([#588](https://github.com/onlooker-community/ecosystem/issues/588)) ([52741ef](https://github.com/onlooker-community/ecosystem/commit/52741eff35bf2402a71ef461bb0ef21f2be3f7bc))

## [0.10.4](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.3...archivist-v0.10.4) (2026-11-10)


### Performance Improvements

* answer config_get from a table the config load builds :card_index: ([#586](https://github.com/onlooker-community/ecosystem/issues/586)) ([34c8b93](https://github.com/onlooker-community/ecosystem/commit/34c8b93ddfc7565a1dfc5a857ea467a099fd3d9c))

## [0.10.3](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.2...archivist-v0.10.3) (2026-11-09)


### Performance Improvements

* start fewer processes in the libs every hook loads :feather: ([#584](https://github.com/onlooker-community/ecosystem/issues/584)) ([dad527e](https://github.com/onlooker-community/ecosystem/commit/dad527ee3dd2b8b8bf95879939c36f9cc2c56fcc))

## [0.10.2](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.1...archivist-v0.10.2) (2026-11-08)


### Bug Fixes

* **cartographer:** find global instruction files in CLAUDE_CONFIG_DIR :compass: ([#580](https://github.com/onlooker-community/ecosystem/issues/580)) ([c1b2759](https://github.com/onlooker-community/ecosystem/commit/c1b275902c025e49afb7d18de88578280a10dcf8))

## [0.10.1](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.10.0...archivist-v0.10.1) (2026-11-08)


### Performance Improvements

* **emit:** find the emitter in one sort, not one per version :zap: ([#568](https://github.com/onlooker-community/ecosystem/issues/568)) ([2bc0d0e](https://github.com/onlooker-community/ecosystem/commit/2bc0d0eccef4ef3e5e56f1a9dc8f5fd844ab384c))

## [0.10.0](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.9.8...archivist-v0.10.0) (2026-11-07)


### Features

* **hook-health:** record which kind of SessionStart a run was :mag: ([#566](https://github.com/onlooker-community/ecosystem/issues/566)) ([b2413cb](https://github.com/onlooker-community/ecosystem/commit/b2413cb670502823d8688ad27b0dbeb2cebef7f3))

## [0.9.8](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.9.7...archivist-v0.9.8) (2026-11-07)


### Performance Improvements

* **archivist:** stop paying locale and regex costs to rank :scissors: ([#564](https://github.com/onlooker-community/ecosystem/issues/564)) ([82de943](https://github.com/onlooker-community/ecosystem/commit/82de943418fdf9a1176674e973cf684ad51e8faa))

## [0.9.7](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.9.6...archivist-v0.9.7) (2026-11-03)


### Bug Fixes

* **archivist:** parse the corpus once per injection :zap: ([#535](https://github.com/onlooker-community/ecosystem/issues/535)) ([7109996](https://github.com/onlooker-community/ecosystem/commit/7109996b6d31dd2a2a0f2e988414b1f226906698))

## [0.9.6](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.9.5...archivist-v0.9.6) (2026-11-01)


### Bug Fixes

* **skills:** make skill shell blocks run from the tool shell :shell: ([#527](https://github.com/onlooker-community/ecosystem/issues/527)) ([dbbaee2](https://github.com/onlooker-community/ecosystem/commit/dbbaee23a28e1d6c3853b6b4d44ff00410503388))

## [0.9.5](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.9.4...archivist-v0.9.5) (2026-10-25)


### Bug Fixes

* **plugins:** run every nested claude -p with hooks off :scissors: ([#494](https://github.com/onlooker-community/ecosystem/issues/494)) ([c6f4123](https://github.com/onlooker-community/ecosystem/commit/c6f4123f56ba63ff72bf2d17ac6b91fca4e5e349))

## [0.9.4](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.9.3...archivist-v0.9.4) (2026-10-18)


### Bug Fixes

* **archivist:** let a mining backlog drain instead of wedging :unlock: ([#466](https://github.com/onlooker-community/ecosystem/issues/466)) ([31358fa](https://github.com/onlooker-community/ecosystem/commit/31358fa1bf002edbcd70c3b91605c212c84b6290))

## [0.9.3](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.9.2...archivist-v0.9.3) (2026-10-18)


### Bug Fixes

* **archivist:** a body of only metadata is not a rationale :broom: ([#457](https://github.com/onlooker-community/ecosystem/issues/457)) ([cf462d2](https://github.com/onlooker-community/ecosystem/commit/cf462d259dba123b69bb091ef8be96d726bbf3f1))

## [0.9.2](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.9.1...archivist-v0.9.2) (2026-10-17)


### Bug Fixes

* **archivist:** make a re-mine overwrite, the way its id promised :recycle: ([#455](https://github.com/onlooker-community/ecosystem/issues/455)) ([23c7e65](https://github.com/onlooker-community/ecosystem/commit/23c7e65d2193b0e785b0e1731db7fa6a2eb04da2))

## [0.9.1](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.9.0...archivist-v0.9.1) (2026-10-13)


### Performance Improvements

* **project-key:** try the fast hash tiers first :zap: ([#437](https://github.com/onlooker-community/ecosystem/issues/437)) ([9a5a3ab](https://github.com/onlooker-community/ecosystem/commit/9a5a3ab2eaeb2e00a4d16c50f39eb070ebf62e78))

## [0.9.0](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.8.2...archivist-v0.9.0) (2026-10-12)


### Features

* **envelope:** attribute every event to a repository :world_map: ([#435](https://github.com/onlooker-community/ecosystem/issues/435)) ([ab3fe4d](https://github.com/onlooker-community/ecosystem/commit/ab3fe4d1fd2c6f11d1284a8515efed732ef2aafb))

## [0.8.2](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.8.1...archivist-v0.8.2) (2026-10-11)


### Bug Fixes

* **plugins:** one project-key lib, not thirteen :detective: ([#432](https://github.com/onlooker-community/ecosystem/issues/432)) ([598b670](https://github.com/onlooker-community/ecosystem/commit/598b670195bc6e717f3172bd06c240a70b39ee73))

## [0.8.1](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.8.0...archivist-v0.8.1) (2026-10-05)


### Bug Fixes

* **plugins:** read config ints as ints in inspector, librarian, archivist :shield: ([#419](https://github.com/onlooker-community/ecosystem/issues/419)) ([5ac710b](https://github.com/onlooker-community/ecosystem/commit/5ac710bc35b96ea0881fb1e4969378252a48ed43))

## [0.8.0](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.7.6...archivist-v0.8.0) (2026-10-04)


### Features

* **config:** add a validating integer accessor :shield: ([#415](https://github.com/onlooker-community/ecosystem/issues/415)) ([879969e](https://github.com/onlooker-community/ecosystem/commit/879969ecc01cf1e293135d52c77aab4985575221))

## [0.7.6](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.7.5...archivist-v0.7.6) (2026-09-22)


### Bug Fixes

* **hook-health:** stop a re-source relabeling lib_schema :relieved: ([#369](https://github.com/onlooker-community/ecosystem/issues/369)) ([ff2868f](https://github.com/onlooker-community/ecosystem/commit/ff2868f0f609ec29a1efcf665d873d0e5185ba82))

## [0.7.5](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.7.4...archivist-v0.7.5) (2026-09-21)


### Bug Fixes

* **hook-health:** stop hooks/.. erasing the plugin name :label: ([#367](https://github.com/onlooker-community/ecosystem/issues/367)) ([90af8c1](https://github.com/onlooker-community/ecosystem/commit/90af8c19df9c3536695eaad585608a87a874947d))

## [0.7.4](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.7.3...archivist-v0.7.4) (2026-09-20)


### Bug Fixes

* **archivist:** write null when a commit has no session :see_no_evil: ([#355](https://github.com/onlooker-community/ecosystem/issues/355)) ([5474e20](https://github.com/onlooker-community/ecosystem/commit/5474e207ad058acbe11ce31e2828315a01460c37))

## [0.7.3](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.7.2...archivist-v0.7.3) (2026-09-19)


### Bug Fixes

* **archivist:** stop re-serializing the corpus once per artifact :zap: ([#346](https://github.com/onlooker-community/ecosystem/issues/346)) ([9c5f7e9](https://github.com/onlooker-community/ecosystem/commit/9c5f7e9e3c1408eb294bdf8a6485378b86f95ddd))

## [0.7.2](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.7.1...archivist-v0.7.2) (2026-09-19)


### Bug Fixes

* **hook-health:** see the runs that die without a trap :footprints: ([#341](https://github.com/onlooker-community/ecosystem/issues/341)) ([92a1a59](https://github.com/onlooker-community/ecosystem/commit/92a1a59d26e571dd13698125346c9144766c23b6))
* **hook-health:** stop reading a killed hook as a healthy one :mag: ([#343](https://github.com/onlooker-community/ecosystem/issues/343)) ([6dfaaaf](https://github.com/onlooker-community/ecosystem/commit/6dfaaafe82c91e47606631f0675bba42f30b4230))

## [0.7.1](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.7.0...archivist-v0.7.1) (2026-09-13)


### Bug Fixes

* **config:** resolve settings roots in the loader, not at call sites :compass: ([#327](https://github.com/onlooker-community/ecosystem/issues/327)) ([50c5687](https://github.com/onlooker-community/ecosystem/commit/50c56873299401296a6ba6436adba3d56477f331))

## [0.7.0](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.6.1...archivist-v0.7.0) (2026-09-12)


### Features

* **archivist:** mine commits, so the lesson pipeline has an input :pick: ([#324](https://github.com/onlooker-community/ecosystem/issues/324)) ([616f437](https://github.com/onlooker-community/ecosystem/commit/616f4379fcff444d0685d05d4de8b0acfb81b9f0))

## [0.6.1](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.6.0...archivist-v0.6.1) (2026-09-10)


### Bug Fixes

* **ecosystem:** let each hook keep its own name in the health log :mag: ([#309](https://github.com/onlooker-community/ecosystem/issues/309)) ([de701bf](https://github.com/onlooker-community/ecosystem/commit/de701bf958134709d0884aef018619c685b227de))

## [0.6.0](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.5.0...archivist-v0.6.0) (2026-09-08)


### Features

* **ecosystem:** stamp the plugin version each session actually runs :mag: ([#305](https://github.com/onlooker-community/ecosystem/issues/305)) ([d58361d](https://github.com/onlooker-community/ecosystem/commit/d58361dbd22909d683087e1a0dde1d644cff6e42))

## [0.5.0](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.4.8...archivist-v0.5.0) (2026-09-07)


### Features

* **hook-health:** let a record say which vendored copy wrote it :fingerprint: ([#290](https://github.com/onlooker-community/ecosystem/issues/290)) ([37bdbe5](https://github.com/onlooker-community/ecosystem/commit/37bdbe55ec5a01ece82c34dfc8ee95a6c2eda64b))

## [0.4.8](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.4.7...archivist-v0.4.8) (2026-09-06)


### Bug Fixes

* **events:** emit through the newest ecosystem, not the first one listed :satellite: ([#276](https://github.com/onlooker-community/ecosystem/issues/276)) ([1b3541c](https://github.com/onlooker-community/ecosystem/commit/1b3541c8bbeaf9c00a992ee339e2a726fa9e087c))

## [0.4.7](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.4.6...archivist-v0.4.7) (2026-09-06)


### Bug Fixes

* **archivist:** validate paths against the tree they came from, and emit through the current substrate :card_index_dividers: ([#271](https://github.com/onlooker-community/ecosystem/issues/271)) ([d3f2d39](https://github.com/onlooker-community/ecosystem/commit/d3f2d39bf98538071a2800c6f63425f5f71d4a6d))

## [0.4.6](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.4.5...archivist-v0.4.6) (2026-09-05)


### Bug Fixes

* **hooks:** attribute nested sessions to their own id :straight_ruler: ([#252](https://github.com/onlooker-community/ecosystem/issues/252)) ([74b34ec](https://github.com/onlooker-community/ecosystem/commit/74b34ecdc038d1e90b7a236077601ea1b6ec9ee8))

## [0.4.5](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.4.4...archivist-v0.4.5) (2026-09-03)


### Bug Fixes

* **hooks:** make the claude re-entrancy guard a rule, not a habit :repeat: ([#244](https://github.com/onlooker-community/ecosystem/issues/244)) ([e75fe74](https://github.com/onlooker-community/ecosystem/commit/e75fe74d4006b5adb4bdcdebbd3a397c49684a9c))

## [0.4.4](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.4.3...archivist-v0.4.4) (2026-09-03)


### Performance Improvements

* **clock:** stop paying python3 to ask what time it is :zap: ([#239](https://github.com/onlooker-community/ecosystem/issues/239)) ([2be081c](https://github.com/onlooker-community/ecosystem/commit/2be081c36ac7dd907ca55ce49bba51764aeb4396))

## [0.4.3](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.4.2...archivist-v0.4.3) (2026-09-03)


### Bug Fixes

* **config:** honor CLAUDE_CONFIG_DIR for user settings :mag: ([#237](https://github.com/onlooker-community/ecosystem/issues/237)) ([057a40d](https://github.com/onlooker-community/ecosystem/commit/057a40d65d221dadef9d6fda235c87e032375235))

## [0.4.2](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.4.1...archivist-v0.4.2) (2026-08-30)


### Bug Fixes

* **hook-health:** register before sourcing so spans are comparable :straight_ruler: ([#217](https://github.com/onlooker-community/ecosystem/issues/217)) ([20e620a](https://github.com/onlooker-community/ecosystem/commit/20e620a0aacf018993130e05749e8b4e6199726c))

## [0.4.1](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.4.0...archivist-v0.4.1) (2026-08-30)


### Bug Fixes

* **hook-health:** make duration_ms mean what it claims :straight_ruler: ([#215](https://github.com/onlooker-community/ecosystem/issues/215)) ([0db5750](https://github.com/onlooker-community/ecosystem/commit/0db57505a8beb1fee915457875ed45018de0ec40))

## [0.4.0](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.3.3...archivist-v0.4.0) (2026-08-29)


### Features

* **hook-health:** measure latency for every plugin hook :bar_chart: ([#213](https://github.com/onlooker-community/ecosystem/issues/213)) ([afcc9ff](https://github.com/onlooker-community/ecosystem/commit/afcc9ffebb206a78330f03a17f82b20198873c37))

## [0.3.3](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.3.2...archivist-v0.3.3) (2026-08-29)


### Bug Fixes

* **plugins:** vendor config-loader.sh into every plugin :relieved: ([#209](https://github.com/onlooker-community/ecosystem/issues/209)) ([b23c291](https://github.com/onlooker-community/ecosystem/commit/b23c291a1283324171a6fd414a2ecc7b3e766eb4))

## [0.3.2](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.3.1...archivist-v0.3.2) (2026-08-22)


### Bug Fixes

* **config:** let every config lib find the loader from its own path :broom: ([#198](https://github.com/onlooker-community/ecosystem/issues/198)) ([249fe41](https://github.com/onlooker-community/ecosystem/commit/249fe41bf191db48239c2028ba77a10b3dcb03af))

## [0.3.1](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.3.0...archivist-v0.3.1) (2026-08-01)


### Bug Fixes

* **plugins:** glob-discover ecosystem root so sub-plugins work from cache :relieved: ([#110](https://github.com/onlooker-community/ecosystem/issues/110)) ([3639240](https://github.com/onlooker-community/ecosystem/commit/3639240383e1b820e5d8ea42639e0b863ef0d90e))

## [0.3.0](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.2.0...archivist-v0.3.0) (2026-07-03)


### Features

* **plugins:** installation enables plugins — remove per-plugin 'enabled' config key ([#108](https://github.com/onlooker-community/ecosystem/issues/108)) ([45e4e6b](https://github.com/onlooker-community/ecosystem/commit/45e4e6bd29a0a7545dbd5007bf3f09600e1be391))

## [0.2.0](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.1.0...archivist-v0.2.0) (2026-06-24)


### Features

* **plugins:** persist structured JSON and emit onlooker.artifact.ready :outbox_tray: ([#103](https://github.com/onlooker-community/ecosystem/issues/103)) ([9b689a4](https://github.com/onlooker-community/ecosystem/commit/9b689a41aa4bdb481fef93b484e6446da731e8f1))

## [0.1.0](https://github.com/onlooker-community/ecosystem/compare/archivist-v0.0.1...archivist-v0.1.0) (2026-05-23)


### Features

* **archivist:** introduce structured session memory plugin :rocket: ([378fff3](https://github.com/onlooker-community/ecosystem/commit/378fff3c14b40644af45b1a2335992e7b0428160))
